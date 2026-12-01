import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/api/api_client.dart';
import '../core/iraq_phone_formatter.dart';
import '../core/localization/app_strings.dart';
import '../core/theme/admin_breakpoints.dart';
import '../widgets/admin_top_header.dart';
import '../widgets/bulk_delete_bar.dart';
import '../widgets/common_widgets.dart';
import '../core/theme/app_theme.dart';

import '../rega_i18n.dart';
import '../rega_colors.dart';
import '../widgets/send_customer_notification_dialog.dart';
/// Representation of a customer row from live `/admin/customers` data.
class CustomerItem {
  final int id;
  final String name;
  final String phone;
  final String city;
  final int totalOrders;
  final num totalSpent;
  final String registerDate;
  final bool isActive;
  final bool isFemale;

  CustomerItem({
    required this.id,
    required this.name,
    required this.phone,
    required this.city,
    required this.totalOrders,
    required this.totalSpent,
    required this.registerDate,
    required this.isActive,
    this.isFemale = false,
  });

  CustomerItem copyWith({
    int? id,
    String? name,
    String? phone,
    String? city,
    int? totalOrders,
    num? totalSpent,
    String? registerDate,
    bool? isActive,
    bool? isFemale,
  }) {
    return CustomerItem(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      city: city ?? this.city,
      totalOrders: totalOrders ?? this.totalOrders,
      totalSpent: totalSpent ?? this.totalSpent,
      registerDate: registerDate ?? this.registerDate,
      isActive: isActive ?? this.isActive,
      isFemale: isFemale ?? this.isFemale,
    );
  }
}

class CustomersScreen extends StatefulWidget {
  final ApiClient api;
  final String lang;

  const CustomersScreen({
    super.key,
    required this.api,
    required this.lang,
  });

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  final TextEditingController _topSearchCtrl = TextEditingController();
  Timer? _refreshTimer;

  /// Stable filter keys (not localized) so EN/AR/KU switches don't break filters.
  String _selectedCity = 'all'; // 'all' | DB city (KU)
  String _selectedStatus = 'all'; // all | active | inactive
  String _selectedPeriod = 'this_month'; // this_month | last_month | this_year
  int _currentPage = 1;
  static const int _pageSize = 10;

  // Live KPI Metrics from PostgreSQL database (formatted in build via lang)
  int _totalCustomers = 0;
  int _activeCustomers = 0;
  int _newThisMonth = 0;
  int _todayOrders = 0;

  /// Last 6 months new-customer series from `/admin/dashboard`
  List<Map<String, dynamic>> _newCustomersChart = [];
  int _newCustomersYMax = 4;

  String get _lang => widget.lang;

  String _d(dynamic input) => AppStrings.digits(input, _lang);

  static int _niceCeiling(int value) {
    if (value <= 0) return 4;
    if (value <= 4) return 4;
    final step = value <= 20
        ? 5
        : value <= 100
            ? 10
            : value <= 500
                ? 50
                : value <= 2000
                    ? 100
                    : 500;
    return ((value / step).ceil() * step);
  }

  List<CustomerItem> _customers = [];
  bool _selectionMode = false;
  final Set<int> _selectedIds = {};
  bool _bulkBusy = false;

  @override
  void initState() {
    super.initState();
    _loadFromBackend();
    _refreshTimer = Timer.periodic(const Duration(seconds: 4), (_) => _loadFromBackend(silent: true));
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _topSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadFromBackend({bool silent = false}) async {
    try {
      final res = await widget.api.getCustomers();

      // Live new-customers monthly series + KPIs from dashboard analytics
      List<Map<String, dynamic>> chartSeries = _newCustomersChart;
      int newThisMonthCount = -1;
      int todayOrdersKpi = -1;
      try {
        final dash = await widget.api.getDashboard(days: 30);
        final rawChart = dash['new_customers_chart'] as List<dynamic>? ?? [];
        chartSeries = rawChart.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        final kpis = dash['kpis'] as Map<String, dynamic>? ?? {};
        newThisMonthCount = (kpis['new_customers_this_month'] as num?)?.toInt() ??
            (chartSeries.isNotEmpty ? ((chartSeries.last['count'] as num?)?.toInt() ?? 0) : 0);
        todayOrdersKpi = (kpis['today_orders'] as num?)?.toInt() ?? -1;
      } catch (_) {}

      if (!mounted) return;

      final mapped = res.map((m) {
        final map = m as Map<String, dynamic>;
        final addresses = map['addresses'] as List<dynamic>? ?? [];
        final rawCity = map['city']?.toString();
        final addrCity = addresses.isNotEmpty
            ? (addresses.first as Map<String, dynamic>)['city']?.toString()
            : null;
        final city = AppStrings.cityDbValue(
          (rawCity != null && rawCity.trim().isNotEmpty)
              ? rawCity
              : (addrCity != null && addrCity.trim().isNotEmpty)
                  ? addrCity
                  : 'کەلار',
        );
        final orderCount = (map['orders_count'] as num?)?.toInt() ??
            (map['customer_orders_count'] as num?)?.toInt() ??
            0;
        final spent = (map['total_spent'] as num?) ?? 0;
        final createdAt = map['created_at']?.toString() ?? '2026-11-09';
        return CustomerItem(
          id: (map['id'] as num?)?.toInt() ?? 0,
          name: map['name']?.toString() ?? AppStrings.tr('customer_fallback', _lang),
          phone: map['phone']?.toString() ?? '0750 000 ****',
          city: city,
          totalOrders: orderCount,
          totalSpent: spent,
          registerDate: createdAt.split('T').first,
          isActive: map['is_active'] != false,
        );
      }).toList();

      final totalCount = mapped.length;
      final activeCount = mapped.where((c) => c.isActive).length;
      final totalOrders = mapped.fold<int>(0, (sum, c) => sum + c.totalOrders);
      final counts = chartSeries.map((e) => (e['count'] as num?)?.toInt() ?? 0).toList();
      final yMax = _niceCeiling(counts.isEmpty ? 0 : counts.reduce((a, b) => a > b ? a : b));

      setState(() {
        _customers = mapped;
        _selectedIds.removeWhere((id) => !_customers.any((c) => c.id == id));
        _totalCustomers = totalCount;
        _activeCustomers = activeCount;
        _newThisMonth = newThisMonthCount >= 0 ? newThisMonthCount : 0;
        _todayOrders = todayOrdersKpi >= 0 ? todayOrdersKpi : totalOrders;
        _newCustomersChart = chartSeries;
        _newCustomersYMax = yMax;
      });
    } catch (_) {
      // Keep previous rows; silent polls should not disrupt the UI.
      if (!silent) return;
    }
  }

  void _showSnack(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(tx(msg)),
        backgroundColor: error ? RC.bg(Color(0xFFDC2626)) : RC.bg(Color(0xFF16A34A)),
      ),
    );
  }

  List<int> get _filteredCustomerIds =>
      _filteredCustomers.map((c) => c.id).toList();

  void _toggleSelectionMode() {
    setState(() {
      _selectionMode = !_selectionMode;
      if (!_selectionMode) _selectedIds.clear();
    });
  }

  void _clearSelection() {
    setState(() {
      _selectionMode = false;
      _selectedIds.clear();
    });
  }

  void _selectAllFilteredCustomers() {
    setState(() => _selectedIds
      ..clear()
      ..addAll(_filteredCustomerIds));
  }

  void _toggleCustomerSelected(int id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  Future<void> _bulkDeleteCustomers({required bool deleteAll}) async {
    final ids = deleteAll ? _filteredCustomerIds : _selectedIds.toList();
    if (ids.isEmpty) return;
    final ok = await BulkDeleteActions.confirm(
      context: context,
      lang: widget.lang,
      count: ids.length,
      deleteAll: deleteAll,
    );
    if (!ok || !mounted) return;
    setState(() => _bulkBusy = true);
    final result = await BulkDeleteActions.run(
      ids: ids,
      deleteOne: widget.api.deleteCustomer,
    );
    if (!mounted) return;
    setState(() {
      _bulkBusy = false;
      _selectionMode = false;
      _selectedIds.clear();
    });
    _showSnack(
      BulkDeleteActions.resultMessage(widget.lang, result),
      error: result.failed > 0 && result.ok == 0,
    );
    await _loadFromBackend();
  }

  List<CustomerItem> get _filteredCustomers {
    final query = _topSearchCtrl.text.trim().toLowerCase();
    final queryDigits = query.replaceAll(RegExp(r'\D'), '');
    return _customers.where((c) {
      if (query.isNotEmpty) {
        final matchName = c.name.toLowerCase().contains(query);
        final phoneDigits = c.phone.replaceAll(RegExp(r'\D'), '');
        final matchPhone = queryDigits.isNotEmpty
            ? phoneDigits.contains(queryDigits)
            : c.phone.toLowerCase().contains(query);
        final matchId = c.id.toString().contains(query);
        final matchCity = c.city.toLowerCase().contains(query);
        if (!matchName && !matchPhone && !matchId && !matchCity) return false;
      }
      if (_selectedCity != 'all' && c.city != _selectedCity) return false;
      if (_selectedStatus == 'active' && !c.isActive) return false;
      if (_selectedStatus == 'inactive' && c.isActive) return false;
      return true;
    }).toList();
  }

  int get _totalPages {
    final n = _filteredCustomers.length;
    if (n <= 0) return 1;
    return ((n - 1) ~/ _pageSize) + 1;
  }

  List<CustomerItem> _pagedCustomers(List<CustomerItem> list) {
    final totalPages = list.isEmpty ? 1 : ((list.length - 1) ~/ _pageSize) + 1;
    final page = _currentPage.clamp(1, totalPages);
    final start = (page - 1) * _pageSize;
    if (start >= list.length) return const [];
    return list.skip(start).take(_pageSize).toList();
  }

  void _setPage(int page) {
    final max = _totalPages;
    setState(() => _currentPage = page.clamp(1, max));
  }

  void _showAddCustomerDialog({CustomerItem? existing}) {
    final isEdit = existing != null;
    final lang = _lang;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final emailCtrl = TextEditingController();
    final passwordCtrl = TextEditingController();
    final rawCity = AppStrings.cityDbValue(existing?.city ?? 'کەلار');
    String city = AppStrings.knownCitiesKu.contains(rawCity) ? rawCity : 'کەلار';
    bool isActive = existing?.isActive ?? true;
    bool saving = false;
    bool obscurePassword = true;
    String? formError;

    void dialogSnack(BuildContext dialogCtx, String msg, {bool error = false}) {
      ScaffoldMessenger.of(dialogCtx).showSnackBar(
        SnackBar(
          content: Text(tx(msg)),
          backgroundColor: error ? RC.bg(Color(0xFFDC2626)) : RC.bg(Color(0xFF16A34A)),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }

    showDialog(
      context: context,
      barrierDismissible: !saving,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return ScaffoldMessenger(
            child: Builder(
              builder: (messengerCtx) {
                // Prefer in-dialog messenger so errors are visible above the modal.
                void showDialogError(String msg) => dialogSnack(messengerCtx, msg, error: true);

                return Scaffold(
                  backgroundColor: Colors.transparent,
                  body: AlertDialog(
                  insetPadding: AdminBreakpoints.dialogInset(ctx),
                  contentPadding: AdminBreakpoints.dialogContentPadding(ctx),
                  actionsOverflowButtonSpacing: 8,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  title: Text(
                    tx(isEdit
                        ? AppStrings.tr('edit_customer', lang)
                        : AppStrings.tr('add_customer_new', lang)),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                  ),
                  content: SizedBox(
                    width: AdminBreakpoints.dialogWidth(ctx, max: 440),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: AdminBreakpoints.dialogContentMaxHeight(ctx, max: 540),
                      ),
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (formError != null) ...[
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: RC.bg(Color(0xFFFEE2E2)),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: RC.bg(Color(0xFFFECACA))),
                                ),
                                child: Text(
                                  tx(formError!),
                                  style: TextStyle(
                                    color: RC.fg(Color(0xFFB91C1C)),
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],
                            TextField(
                              controller: nameCtrl,
                              enabled: !saving,
                              textInputAction: TextInputAction.next,
                              decoration: InputDecoration(
                                labelText: AppStrings.tr('customer_name_label', lang),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              ),
                            ),
                            const SizedBox(height: 14),
                            TextField(
                              controller: phoneCtrl,
                              enabled: !saving,
                              keyboardType: TextInputType.phone,
                              textInputAction: TextInputAction.next,
                              textDirection: TextDirection.ltr,
                              textAlign: TextAlign.left,
                              inputFormatters: <TextInputFormatter>[IraqPhoneFormatter()],
                              decoration: InputDecoration(
                                labelText: AppStrings.tr('mobile_label', lang),
                                hintText: tx('0750 000 0000'),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              ),
                            ),
                            const SizedBox(height: 14),
                            TextField(
                              controller: emailCtrl,
                              enabled: !saving,
                              keyboardType: TextInputType.emailAddress,
                              textDirection: TextDirection.ltr,
                              textAlign: TextAlign.left,
                              textInputAction: TextInputAction.next,
                              decoration: InputDecoration(
                                labelText: AppStrings.tr('email_optional', lang),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              ),
                            ),
                            const SizedBox(height: 14),
                            TextField(
                              controller: passwordCtrl,
                              enabled: !saving,
                              obscureText: obscurePassword,
                              decoration: InputDecoration(
                                labelText: AppStrings.tr(
                                  isEdit ? 'password_new_optional' : 'password_required_label',
                                  lang,
                                ),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                suffixIcon: IconButton(
                                  onPressed: () => setDialogState(() => obscurePassword = !obscurePassword),
                                  icon: Icon(
                                    obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            DropdownButtonFormField<String>(
                              isExpanded: true,
                              initialValue: city,
                              items: [
                                for (final c in AppStrings.knownCitiesKu)
                                  DropdownMenuItem(
                                    value: c,
                                    child: Text(
                                      tx(AppStrings.cityLabel(c, lang)),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: saving
                                  ? null
                                  : (v) => setDialogState(() => city = v ?? 'کەلار'),
                              decoration: InputDecoration(
                                labelText: AppStrings.tr('city', lang),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              ),
                            ),
                            const SizedBox(height: 14),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              value: !isActive,
                              activeTrackColor: RC.bg(Color(0xFFFECACA)),
                              activeThumbColor: RC.bg(Color(0xFFDC2626)),
                              onChanged: saving
                                  ? null
                                  : (v) => setDialogState(() => isActive = !v),
                              title: Text(
                                AppStrings.tr('block_account', lang),
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              subtitle: Text(
                                tx(isActive
                                    ? AppStrings.tr('account_active', lang)
                                    : AppStrings.tr('account_blocked_hint', lang)),
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  actions: [
                    SizedBox(
                      width: double.infinity,
                      child: Row(
                        children: [
                          if (isEdit) ...[
                            Expanded(
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: RC.fg(Color(0xFFDC2626)),
                                  side: BorderSide(color: RC.bg(Color(0xFFDC2626))),
                                  backgroundColor: RC.bg(Color(0xFFFEE2E2)),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                                ),
                                onPressed: saving
                                    ? null
                                    : () async {
                                        final confirmed = await showDialog<bool>(
                                          context: ctx,
                                          builder: (confirmCtx) => AlertDialog(
                                            insetPadding:
                                                AdminBreakpoints.dialogInset(confirmCtx),
                                            contentPadding:
                                                AdminBreakpoints.dialogContentPadding(confirmCtx),
                                            actionsOverflowButtonSpacing: 8,
                                            title: Text(
                                              AppStrings.tr(
                                                  'confirm_delete_customer_title', lang),
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            content: SingleChildScrollView(
                                              child: Text(AppStrings.tr(
                                                  'confirm_delete_customer_body', lang)),
                                            ),
                                            actions: [
                                              TextButton(
                                                onPressed: () =>
                                                    Navigator.pop(confirmCtx, false),
                                                child: Text(AppStrings.tr('cancel', lang)),
                                              ),
                                              TextButton(
                                                onPressed: () =>
                                                    Navigator.pop(confirmCtx, true),
                                                child: Text(
                                                  AppStrings.tr('delete', lang),
                                                  style: TextStyle(
                                                    color: RC.fg(Color(0xFFDC2626)),
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                        if (confirmed != true || !ctx.mounted) return;
                                        setDialogState(() {
                                          saving = true;
                                          formError = null;
                                        });
                                        var deleted = false;
                                        try {
                                          await widget.api.deleteCustomer(existing.id);
                                          deleted = true;
                                          if (ctx.mounted) Navigator.pop(ctx);
                                          _showSnack(
                                              AppStrings.tr('customer_deleted', lang));
                                          try {
                                            await _loadFromBackend();
                                          } catch (_) {}
                                        } catch (e) {
                                          if (!ctx.mounted) return;
                                          setDialogState(() => formError = e.toString());
                                          showDialogError(e.toString());
                                        } finally {
                                          if (!deleted && ctx.mounted) {
                                            setDialogState(() => saving = false);
                                          }
                                        }
                                      },
                                child: Text(
                                  AppStrings.tr('delete', lang),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Expanded(
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: RC.bg(Color(0xFFDC2626)),
                                foregroundColor: RC.fg(Colors.white),
                                disabledBackgroundColor:
                                    RC.bg(Color(0xFFDC2626)).withValues(alpha: 0.5),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                              ),
                              onPressed: saving ? null : () => Navigator.pop(ctx),
                              child: Text(
                                AppStrings.tr('cancel', lang),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: RC.bg(Color(0xFF16A34A)),
                                foregroundColor: RC.fg(Colors.white),
                                disabledBackgroundColor:
                                    RC.bg(Color(0xFF16A34A)).withValues(alpha: 0.5),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                              ),
                              onPressed: saving
                                  ? null
                                  : () async {
                                      final name = nameCtrl.text.trim();
                                      final phoneRaw = phoneCtrl.text.trim();
                                      final phone =
                                          IraqPhoneFormatter.digitsOnly(phoneRaw);
                                      final email = emailCtrl.text.trim();
                                      final password = passwordCtrl.text.trim();

                                      if (name.isEmpty || phoneRaw.isEmpty) {
                                        final msg = AppStrings.tr(
                                            'customer_name_phone_required', lang);
                                        setDialogState(() => formError = msg);
                                        showDialogError(msg);
                                        return;
                                      }
                                      if (!IraqPhoneFormatter.isValidIraqMobile(
                                          phoneRaw)) {
                                        final msg = AppStrings.tr(
                                            'customer_phone_invalid', lang);
                                        setDialogState(() => formError = msg);
                                        showDialogError(msg);
                                        return;
                                      }
                                      if (isEdit && existing.id <= 0) {
                                        final msg = AppStrings.tr(
                                            'customer_invalid_id', lang);
                                        setDialogState(() => formError = msg);
                                        showDialogError(msg);
                                        return;
                                      }
                                      if (!isEdit && password.isEmpty) {
                                        final msg = AppStrings.tr(
                                            'customer_password_required', lang);
                                        setDialogState(() => formError = msg);
                                        showDialogError(msg);
                                        return;
                                      }
                                      if ((!isEdit || password.isNotEmpty) &&
                                          password.length < 6) {
                                        final msg = AppStrings.tr(
                                            'customer_password_min', lang);
                                        setDialogState(() => formError = msg);
                                        showDialogError(msg);
                                        return;
                                      }

                                      setDialogState(() {
                                        saving = true;
                                        formError = null;
                                      });
                                      var succeeded = false;
                                      try {
                                        final payload = <String, dynamic>{
                                          'name': name,
                                          'phone': phone,
                                          'city': city,
                                          'is_active': isActive,
                                          if (email.isNotEmpty) 'email': email,
                                          if (password.isNotEmpty)
                                            'password': password,
                                        };
                                        if (isEdit) {
                                          await widget.api
                                              .updateCustomer(existing.id, payload);
                                        } else {
                                          await widget.api.createCustomer(payload);
                                        }
                                        succeeded = true;
                                        if (ctx.mounted) Navigator.pop(ctx);
                                        _showSnack(
                                          AppStrings.tr(
                                            isEdit
                                                ? 'customer_updated'
                                                : 'customer_created',
                                            lang,
                                          ),
                                        );
                                        try {
                                          await _loadFromBackend();
                                        } catch (_) {}
                                      } catch (e) {
                                        if (!ctx.mounted) return;
                                        final msg = e.toString();
                                        setDialogState(() => formError = msg);
                                        showDialogError(msg);
                                      } finally {
                                        if (!succeeded && ctx.mounted) {
                                          setDialogState(() => saving = false);
                                        }
                                      }
                                    },
                              child: saving
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Text(
                                      AppStrings.tr(isEdit ? 'save' : 'add', lang),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                );
              },
            ),
          );
        },
      ),
    ).whenComplete(() {
      nameCtrl.dispose();
      phoneCtrl.dispose();
      emailCtrl.dispose();
      passwordCtrl.dispose();
    });
  }

  Future<void> _showCustomerDetailsDialog(CustomerItem c) async {
    final lang = _lang;
    Map<String, dynamic> detail = {};
    List<dynamic> addresses = const [];
    List<dynamic> orders = const [];
    try {
      detail = await widget.api.getCustomerDetails(c.id);
      addresses = detail['addresses'] as List<dynamic>? ?? [];
      orders = detail['customer_orders'] as List<dynamic>? ?? [];
    } catch (_) {
      detail = {
        'id': c.id,
        'name': c.name,
        'phone': c.phone,
        'city': c.city,
        'is_active': c.isActive,
        'created_at': c.registerDate,
        'total_spent': c.totalSpent,
        'customer_orders_count': c.totalOrders,
      };
    }
    if (!mounted) return;

    final name = detail['name']?.toString() ?? c.name;
    final phone = detail['phone']?.toString() ?? c.phone;
    final email = detail['email']?.toString() ?? '';
    final cityRaw = AppStrings.cityDbValue(
      (detail['city']?.toString().trim().isNotEmpty == true)
          ? detail['city'].toString()
          : c.city,
    );
    final isActive = detail['is_active'] != false;
    final spent = (detail['total_spent'] as num?) ?? c.totalSpent;
    final orderCount = (detail['customer_orders_count'] as num?)?.toInt() ??
        (detail['orders_count'] as num?)?.toInt() ??
        c.totalOrders;
    final createdAt = (detail['created_at']?.toString() ?? c.registerDate).split('T').first;

    await showDialog(
      context: context,
      builder: (ctx) {
        final surfaces = AdminSurfaces.of(ctx);
        return Dialog(
          insetPadding: AdminBreakpoints.dialogInset(ctx),
          backgroundColor: surfaces.dialog,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: AdminBreakpoints.dialogWidth(ctx, max: 560),
              maxHeight: AdminBreakpoints.dialogContentMaxHeight(ctx, max: 640),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 12, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tx(name),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 17,
                                color: surfaces.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              tx('#${_d(detail['id'] ?? c.id)} · ${AppStrings.cityLabel(cityRaw, lang)}'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: surfaces.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      _buildStatusBadge(isActive),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        icon: Icon(Icons.close_rounded, color: surfaces.textSecondary),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: surfaces.hairline),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildDetailSection(
                          title: AppStrings.tr('customer_account', lang),
                          children: [
                            _buildDetailRow(AppStrings.tr('col_customer_id', lang), '#${_d(detail['id'] ?? c.id)}', ltrValue: true),
                            _buildDetailRow(AppStrings.tr('col_status', lang), isActive ? AppStrings.tr('active', lang) : AppStrings.tr('inactive', lang)),
                            _buildDetailRow(AppStrings.tr('col_register_date', lang), createdAt, ltrValue: true),
                            _buildDetailRow(AppStrings.tr('col_total_orders', lang), _d(orderCount)),
                            _buildDetailRow(AppStrings.tr('col_total_spent', lang), formatIqd(spent, lang: lang), ltrValue: true),
                          ],
                        ),
                        const SizedBox(height: 14),
                        _buildDetailSection(
                          title: AppStrings.tr('customer_contact', lang),
                          children: [
                            _buildDetailRow(AppStrings.tr('phone', lang), phone, ltrValue: true),
                            if (email.isNotEmpty)
                              _buildDetailRow(tx(lang == 'en' ? 'Email' : lang == 'ar' ? 'البريد' : 'ئیمەیڵ'), email, ltrValue: true),
                            _buildDetailRow(AppStrings.tr('city', lang), AppStrings.cityLabel(cityRaw, lang)),
                          ],
                        ),
                        const SizedBox(height: 14),
                        _buildDetailSection(
                          title: AppStrings.tr('customer_addresses', lang),
                          children: [
                            if (addresses.isEmpty)
                              Text(
                                tx(AppStrings.tr('no_addresses', lang)),
                                style: TextStyle(fontSize: 12.5, color: surfaces.textSecondary, fontWeight: FontWeight.w600),
                              )
                            else
                              ...addresses.map((a) {
                                final m = a as Map<String, dynamic>;
                                final label = m['label']?.toString() ?? '';
                                final line = m['address_line']?.toString() ?? '';
                                final hood = m['neighborhood'] is Map
                                    ? (m['neighborhood'] as Map)['name_ku']?.toString() ?? ''
                                    : '';
                                final text = [
                                  if (label.isNotEmpty) label,
                                  if (line.isNotEmpty) line,
                                  if (hood.isNotEmpty) hood,
                                ].join(' · ');
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: Text(
                                    tx(text.isEmpty ? '—' : text),
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: surfaces.textPrimary,
                                    ),
                                  ),
                                );
                              }),
                          ],
                        ),
                        const SizedBox(height: 14),
                        _buildDetailSection(
                          title: AppStrings.tr('customer_order_history', lang),
                          children: [
                            if (orders.isEmpty)
                              Text(
                                tx(AppStrings.tr('no_customer_orders', lang)),
                                style: TextStyle(fontSize: 12.5, color: surfaces.textSecondary, fontWeight: FontWeight.w600),
                              )
                            else
                              ...orders.take(12).map((o) {
                                final m = o as Map<String, dynamic>;
                                final store = m['store'] is Map
                                    ? (m['store'] as Map)['name_ku']?.toString() ?? ''
                                    : '';
                                return Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: surfaces.mutedFill,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: surfaces.hairline),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      Text(
                                        tx('${m['order_number'] ?? ''} · $store'),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 12.5,
                                          color: surfaces.textPrimary,
                                        ),
                                      ),
                                      if ((m['delivery_address']?.toString() ?? '').isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          tx('${m['delivery_address']}'),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontSize: 11.5, color: surfaces.textSecondary),
                                        ),
                                      ],
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 6,
                                        alignment: WrapAlignment.spaceBetween,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            tx(formatIqd(m['total_amount'] as num?, lang: lang)),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w900,
                                              color: RegaColors.emeraldDark,
                                              fontSize: 12.5,
                                            ),
                                          ),
                                          StatusBadge(
                                            status: m['status']?.toString() ?? 'pending',
                                            lang: lang,
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                );
                              }),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                Divider(height: 1, color: surfaces.hairline),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () async {
                          Navigator.pop(ctx);
                          final ok = await showSendCustomerNotificationDialog(
                            context,
                            api: widget.api,
                            lang: lang,
                            preselectedIds: {c.id},
                            preselectedLabel: '${c.name} ${c.phone}'.trim(),
                          );
                          if (ok && mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(tx('ئاگاداری نێردرا — لە سندوقی ئەپی کڕیار دەردەکەوێت')),
                                backgroundColor: RegaColors.emeraldDark,
                              ),
                            );
                          }
                        },
                        child: Text(tx('ناردنی ئاگاداری')),
                      ),
                      OutlinedButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _showAddCustomerDialog(existing: c);
                        },
                        child: Text(AppStrings.tr('edit', lang)),
                      ),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: RC.bg(const Color(0xFF0F172A)),
                          foregroundColor: RC.fg(Colors.white),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          elevation: 0,
                        ),
                        onPressed: () => Navigator.pop(ctx),
                        child: Text(AppStrings.tr('close', lang), style: const TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildDetailSection({required String title, required List<Widget> children}) {
    final surfaces = AdminSurfaces.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surfaces.mutedFill,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: surfaces.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tx(title),
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w900,
              color: surfaces.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, {bool ltrValue = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: ResponsiveDetailRow(
        label: label,
        value: value,
        ltrValue: ltrValue,
        labelStyle: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: RC.fg(Color(0xFF64748B))),
        valueStyle: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: RC.fg(Color(0xFF0F172A))),
      ),
    );
  }

  // ============================================================================
  // BUILD SCREEN
  // ============================================================================
  @override
  Widget build(BuildContext context) {
    final filtered = _filteredCustomers;
    final padH = AdminBreakpoints.pagePadH(context);
    return Directionality(
      textDirection: widget.lang == 'en' ? TextDirection.ltr : TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: SingleChildScrollView(
          padding: EdgeInsets.symmetric(horizontal: padH, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildTopHeader(),
              const SizedBox(height: 12),
              BulkDeleteBar(
                lang: _lang,
                selectionMode: _selectionMode,
                selectedCount: _selectedIds.length,
                totalCount: filtered.length,
                busy: _bulkBusy,
                onToggleSelectionMode: _toggleSelectionMode,
                onSelectAll: _selectAllFilteredCustomers,
                onClearSelection: _clearSelection,
                onDeleteSelected: () => _bulkDeleteCustomers(deleteAll: false),
                onDeleteAll: () => _bulkDeleteCustomers(deleteAll: true),
                extraActions: [
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: RC.fg(const Color(0xFF0F172A)),
                      side: BorderSide(color: RC.bg(const Color(0xFFE2E8F0))),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: _bulkBusy
                        ? null
                        : () async {
                            final ok = await showSendCustomerNotificationDialog(
                              context,
                              api: widget.api,
                              lang: _lang,
                            );
                            if (ok && context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(tx('ئاگاداری نێردرا — لە سندوقی ئەپی کڕیار دەردەکەوێت')),
                                  backgroundColor: RegaColors.emeraldDark,
                                ),
                              );
                            }
                          },
                    child: Text(
                      tx('ناردنی ئاگاداری'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: RC.bg(const Color(0xFFEA580C)),
                      foregroundColor: RC.fg(Colors.white),
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: _bulkBusy ? null : () => _showAddCustomerDialog(),
                    child: Text(
                      AppStrings.tr('add_customer', _lang),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _buildKPICardsRow(),
              const SizedBox(height: 12),
              _buildMiddleSection(),
              const SizedBox(height: 10),
              _buildCustomersTableCard(filtered),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopHeader() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final isCompact = w < AdminBreakpoints.headerCompact;
        final isNarrow = w < 960;
        final titleSize = w < 400 ? 18.0 : 20.0;

        final titleBlock = Text(
          AppStrings.tr('customers_title', _lang),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: titleSize,
            fontWeight: FontWeight.w800,
            height: 1.15,
            color: AdminSurfaces.of(context).textPrimary,
          ),
        );

        final topActions = AdminTopBarRow(
          searchCtrl: _topSearchCtrl,
          hintText: AppStrings.tr('search_customer', _lang),
          onSearchChanged: (_) => setState(() {
            _currentPage = 1;
          }),
        );

        if (isCompact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              topActions,
              const SizedBox(height: 8),
              titleBlock,
            ],
          );
        } else if (isNarrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              titleBlock,
              const SizedBox(height: 8),
              topActions,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: titleBlock),
            const SizedBox(width: 12),
            Flexible(child: topActions),
          ],
        );
      },
    );
  }

  // ============================================================================
  // 2. 4 TOP KPI METRIC SUMMARY CARDS (Matching Screenshot Right to Left)
  // ============================================================================
  Widget _buildKPICardsRow() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final gap = adminKpiGap(width);
        final cols = adminKpiCols(width);
        final cardWidth = AdminBreakpoints.cardWidth(width, cols, gap);
        final lang = _lang;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            SizedBox(
              width: cardWidth,
              child: _buildKPICard(
                title: AppStrings.tr('kpi_total_customers', lang),
                value: _d(_totalCustomers),
                icon: Icons.person_rounded,
                iconBg: RC.bg(Color(0xFFFFEDD5)),
                iconColor: RC.fg(Color(0xFFEA580C)),
              ),
            ),
            SizedBox(
              width: cardWidth,
              child: _buildKPICard(
                title: AppStrings.tr('kpi_active_customers', lang),
                value: _d(_activeCustomers),
                icon: Icons.groups_rounded,
                iconBg: RC.bg(Color(0xFFEFF6FF)),
                iconColor: RC.fg(Color(0xFF2563EB)),
              ),
            ),
            SizedBox(
              width: cardWidth,
              child: _buildKPICard(
                title: AppStrings.tr('kpi_new_this_month', lang),
                value: _d(_newThisMonth),
                icon: Icons.person_add_rounded,
                iconBg: RC.bg(Color(0xFFDCFCE7)),
                iconColor: RC.fg(Color(0xFF16A34A)),
              ),
            ),
            SizedBox(
              width: cardWidth,
              child: _buildKPICard(
                title: AppStrings.tr('kpi_today_orders', lang),
                value: _d(_todayOrders),
                icon: Icons.shopping_cart_outlined,
                iconBg: RC.bg(Color(0xFFFFEDD5)),
                iconColor: RC.fg(Color(0xFFEA580C)),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildKPICard({
    required String title,
    required String value,
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
  }) {
    return AdminKpiTile(
      title: title,
      value: value,
      icon: icon,
      iconBg: iconBg,
      iconColor: iconColor,
    );
  }



  // ============================================================================
  // 3. MIDDLE SECTION: Filters on Right, Chart on Left (in RTL)
  // ============================================================================
  Widget _buildMiddleSection() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= AdminBreakpoints.chartsSideBySide;
        if (isWide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 48,
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: _buildFilterBar(),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 52,
                child: _buildNewCustomersChartCard(),
              ),
            ],
          );
        }
        // Narrow: New Customers chart stacks below filters
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildFilterBar(),
            const SizedBox(height: 10),
            _buildNewCustomersChartCard(),
          ],
        );
      },
    );
  }

  Widget _buildFilterBar() {
    final lang = _lang;
    return LayoutBuilder(
      builder: (context, constraints) {
        final surfaces = AdminSurfaces.of(context);
        final w = constraints.maxWidth;
        final gap = 10.0;
        final cols = w < 480 ? 1 : (w < 800 ? 2 : 3);
        final itemWidth = cols == 1 ? w : AdminBreakpoints.cardWidth(w, cols, gap);

        Widget filterField({required String label, required Widget child}) {
          return SizedBox(
            width: itemWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tx(label),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: surfaces.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                child,
              ],
            ),
          );
        }

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            filterField(
              label: AppStrings.tr('registration_period', lang),
              child: _buildDropdownPill(
                value: _selectedPeriod,
                items: const ['this_month', 'last_month', 'this_year'],
                labels: [
                  AppStrings.tr('this_month', lang),
                  AppStrings.tr('last_month', lang),
                  AppStrings.tr('this_year', lang),
                ],
                onChanged: (v) => setState(() {
                  _selectedPeriod = v ?? 'this_month';
                  _currentPage = 1;
                }),
              ),
            ),
            filterField(
              label: AppStrings.tr('customer_status_filter', lang),
              child: _buildDropdownPill(
                value: _selectedStatus,
                items: const ['all', 'active', 'inactive'],
                labels: [
                  AppStrings.tr('all_statuses', lang),
                  AppStrings.tr('active', lang),
                  AppStrings.tr('inactive', lang),
                ],
                onChanged: (v) => setState(() {
                  _selectedStatus = v ?? 'all';
                  _currentPage = 1;
                }),
              ),
            ),
            filterField(
              label: AppStrings.tr('city', lang),
              child: _buildDropdownPill(
                value: _selectedCity,
                items: ['all', ...AppStrings.knownCitiesKu],
                labels: [
                  AppStrings.tr('all_cities', lang),
                  for (final c in AppStrings.knownCitiesKu) AppStrings.cityLabel(c, lang),
                ],
                onChanged: (v) => setState(() {
                  _selectedCity = v ?? 'all';
                  _currentPage = 1;
                }),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildDropdownPill({
    required String value,
    required List<String> items,
    List<String>? labels,
    required ValueChanged<String?> onChanged,
  }) {
    final surfaces = AdminSurfaces.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 36),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: surfaces.card,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: surfaces.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          isDense: true,
          icon: Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: surfaces.textSecondary),
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: AdminSurfaces.of(context).textPrimary,
          ),
          items: [
            for (var i = 0; i < items.length; i++)
              DropdownMenuItem<String>(
                value: items[i],
                child: Text(
                  tx(labels != null && i < labels.length ? labels[i] : items[i]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: onChanged,
        ),
      ),
    );
  }

  // ============================================================================
  // New Customers Curved Area Line Chart (live last-6-months series)
  // ============================================================================
  Widget _buildNewCustomersChartCard() {
    final counts = _newCustomersChart
        .map((e) => (e['count'] as num?)?.toInt() ?? 0)
        .toList();
    final labels = _newCustomersChart
        .map((e) {
          final m = (e['month'] as num?)?.toInt();
          if (m != null) return AppStrings.monthLabel(m, _lang);
          return e['label_ku']?.toString() ?? '';
        })
        .toList();
    final yMax = _newCustomersYMax;
    final yTicks = List<int>.generate(5, (i) => ((yMax * (4 - i)) / 4).round());

    final surfaces = AdminSurfaces.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: surfaces.cardDecoration(radius: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppStrings.tr('new_customers_chart', _lang),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: surfaces.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          Directionality(
            textDirection: TextDirection.ltr,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 110, maxHeight: 130),
              child: SizedBox(
                height: 112,
                child: Row(
                  children: [
                    // Y-axis labels — fixed width so values never push canvas unevenly
                    SizedBox(
                      width: 34,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: yTicks
                            .map(
                              (v) => Text(
                                tx(v >= 1000
                                    ? '${(v / 1000).toStringAsFixed(v % 1000 == 0 ? 0 : 1)}k'
                                    : '$v'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 9.5,
                                  color: AdminSurfaces.of(context).textTertiary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: counts.isEmpty
                          ? Center(
                              child: Text(
                                tx('...'),
                                style: TextStyle(fontSize: 12, color: RC.fg(Color(0xFF94A3B8))),
                              ),
                            )
                          : CustomPaint(
                              painter: _CustomersChartPainter(
                                values: counts,
                                yMax: yMax,
                                gridColor: AdminSurfaces.of(context).hairline,
                              ),
                              size: Size.infinite,
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          // X-axis Month Labels — actual last 6 calendar months (ku)
          Directionality(
            textDirection: TextDirection.ltr,
            child: Padding(
              padding: const EdgeInsets.only(left: 42),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: (labels.isEmpty
                        ? const ['—', '—', '—', '—', '—', '—']
                        : labels)
                    .map(
                      (label) => Flexible(
                        child: Text(
                          tx(label),
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 9.5,
                            color: AdminSurfaces.of(context).textTertiary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCustomerMobileCard(CustomerItem c) {
    final surfaces = AdminSurfaces.of(context);
    final lang = _lang;
    final selected = _selectedIds.contains(c.id);
    return Material(
      color: selected ? RegaColors.orange.withValues(alpha: 0.08) : Colors.transparent,
      child: InkWell(
        onTap: _selectionMode ? () => _toggleCustomerSelected(c.id) : null,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: surfaces.hairline)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_selectionMode)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: BulkSelectBadge(
                        selected: selected,
                        onChanged: (_) => _toggleCustomerSelected(c.id),
                      ),
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tx(c.name),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 13,
                            color: surfaces.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tx('#${_d(c.id)}'),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: surfaces.textTertiary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  _buildStatusBadge(c.isActive),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      tx(c.phone),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                    ),
                  ),
                  Text(
                    tx('${_d(c.totalOrders)} ${AppStrings.tr('orders_count_suffix', lang)}'),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                      color: RC.fg(const Color(0xFFEA580C)),
                    ),
                  ),
                  Text(
                    tx(formatIqd(c.totalSpent, lang: lang)),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                      color: surfaces.textSecondary,
                    ),
                  ),
                  Text(
                    tx(c.registerDate),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: surfaces.textTertiary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  _buildActionBtn(
                    icon: Icons.notifications_active_outlined,
                    color: RC.fg(const Color(0xFF2563EB)),
                    tooltip: tx('ناردنی ئاگاداری'),
                    onTap: () async {
                      final ok = await showSendCustomerNotificationDialog(
                        context,
                        api: widget.api,
                        lang: _lang,
                        preselectedIds: {c.id},
                        preselectedLabel: '${c.name} ${c.phone}'.trim(),
                      );
                      if (ok && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(tx('ئاگاداری نێردرا — لە سندوقی ئەپی کڕیار دەردەکەوێت')),
                            backgroundColor: RegaColors.emeraldDark,
                          ),
                        );
                      }
                    },
                  ),
                  const SizedBox(width: 8),
                  _buildActionBtn(
                    icon: Icons.visibility_outlined,
                    color: RC.fg(const Color(0xFF475569)),
                    onTap: () => _showCustomerDetailsDialog(c),
                  ),
                  const SizedBox(width: 8),
                  _buildActionBtn(
                    icon: Icons.edit_outlined,
                    color: RC.fg(const Color(0xFF475569)),
                    onTap: () => _showAddCustomerDialog(existing: c),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionBtn({
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
    String? tooltip,
  }) {
    final surfaces = AdminSurfaces.of(context);
    final btn = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(color: surfaces.chipFill, borderRadius: BorderRadius.circular(8)),
        child: Icon(icon, size: 17, color: color),
      ),
    );
    if (tooltip == null) return btn;
    return Tooltip(message: tooltip, child: btn);
  }

  Widget _buildCustomersTableCard(List<CustomerItem> list) {
    final pagedList = _pagedCustomers(list);
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final totalPages = list.isEmpty ? 1 : ((list.length - 1) ~/ _pageSize) + 1;
    final page = _currentPage.clamp(1, totalPages);
    final surfaces = AdminSurfaces.of(context);

    Widget emptyState() => Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Center(
            child: Text(
              AppStrings.tr('no_customers', _lang),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: RC.fg(const Color(0xFF94A3B8)),
              ),
            ),
          ),
        );

    return Container(
      decoration: surfaces.cardDecoration(radius: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 820) {
                return Column(
                  children: [
                    if (list.isEmpty) emptyState() else ...pagedList.map(_buildCustomerMobileCard),
                  ],
                );
              }
              final tableWidth = constraints.maxWidth > 1080 ? constraints.maxWidth : 1080.0;
              return Scrollbar(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: tableWidth,
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: surfaces.mutedFill,
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                            border: Border(bottom: BorderSide(color: surfaces.hairline)),
                          ),
                          child: Row(
                            children: [
                              Expanded(flex: 1, child: Text(AppStrings.tr('col_customer_id', _lang), style: _headerStyle)),
                              const SizedBox(width: 8),
                              Expanded(flex: 3, child: Text(AppStrings.tr('col_customer', _lang), style: _headerStyle)),
                              const SizedBox(width: 8),
                              Expanded(flex: 3, child: Text(AppStrings.tr('col_mobile', _lang), style: _headerStyle)),
                              const SizedBox(width: 8),
                              Expanded(flex: 2, child: Text(AppStrings.tr('col_total_orders', _lang), textAlign: TextAlign.center, style: _headerStyle)),
                              const SizedBox(width: 8),
                              Expanded(flex: 3, child: Text(AppStrings.tr('col_total_spent', _lang), textAlign: TextAlign.center, style: _headerStyle)),
                              const SizedBox(width: 8),
                              Expanded(flex: 2, child: Text(AppStrings.tr('col_status', _lang), textAlign: TextAlign.center, style: _headerStyle)),
                              const SizedBox(width: 8),
                              Expanded(flex: 2, child: Text(AppStrings.tr('col_register_date', _lang), textAlign: TextAlign.center, style: _headerStyle)),
                              const SizedBox(width: 8),
                              SizedBox(width: 112, child: Text(AppStrings.tr('col_action', _lang), textAlign: TextAlign.end, style: _headerStyle)),
                            ],
                          ),
                        ),
                        if (list.isEmpty)
                          emptyState()
                        else
                          ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: pagedList.length,
                            separatorBuilder: (_, _) => Divider(height: 1, color: surfaces.hairline),
                            itemBuilder: (context, index) {
                              final c = pagedList[index];
                              final selected = _selectedIds.contains(c.id);
                              return Material(
                                color: selected
                                    ? RegaColors.orange.withValues(alpha: 0.08)
                                    : Colors.transparent,
                                child: InkWell(
                                  onTap: _selectionMode ? () => _toggleCustomerSelected(c.id) : null,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                    child: Row(
                                      children: [
                                        if (_selectionMode)
                                          Padding(
                                            padding: const EdgeInsetsDirectional.only(end: 8),
                                            child: BulkSelectBadge(
                                              selected: selected,
                                              onChanged: (_) => _toggleCustomerSelected(c.id),
                                            ),
                                          ),
                                        Expanded(
                                          flex: 1,
                                          child: Text(
                                            tx('#${_d(c.id)}'),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 12,
                                              color: surfaces.textSecondary,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          flex: 3,
                                          child: Text(
                                            tx(c.name),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 12.5,
                                              color: surfaces.textPrimary,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          flex: 3,
                                          child: Align(
                                            alignment: AlignmentDirectional.centerStart,
                                            child: Directionality(
                                              textDirection: TextDirection.ltr,
                                              child: Text(
                                                tx(c.phone),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                  color: surfaces.textPrimary,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          flex: 2,
                                          child: Text(
                                            tx(_d(c.totalOrders)),
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w800,
                                              color: surfaces.textPrimary,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          flex: 3,
                                          child: Text(
                                            tx(formatIqd(c.totalSpent, lang: _lang)),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                              color: surfaces.textPrimary,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          flex: 2,
                                          child: Center(child: _buildStatusBadge(c.isActive)),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          flex: 2,
                                          child: Text(
                                            tx(c.registerDate),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: surfaces.textSecondary,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        SizedBox(
                                          width: 112,
                                          child: Row(
                                            mainAxisAlignment: MainAxisAlignment.end,
                                            children: [
                                              _buildActionBtn(
                                                icon: Icons.notifications_active_outlined,
                                                color: RC.fg(const Color(0xFF2563EB)),
                                                tooltip: tx('ناردنی ئاگاداری'),
                                                onTap: () async {
                                                  final ok = await showSendCustomerNotificationDialog(
                                                    context,
                                                    api: widget.api,
                                                    lang: _lang,
                                                    preselectedIds: {c.id},
                                                    preselectedLabel: '${c.name} ${c.phone}'.trim(),
                                                  );
                                                  if (ok && context.mounted) {
                                                    ScaffoldMessenger.of(context).showSnackBar(
                                                      SnackBar(
                                                        content: Text(tx('ئاگاداری نێردرا — لە سندوقی ئەپی کڕیار دەردەکەوێت')),
                                                        backgroundColor: RegaColors.emeraldDark,
                                                      ),
                                                    );
                                                  }
                                                },
                                              ),
                                              const SizedBox(width: 6),
                                              _buildActionBtn(
                                                icon: Icons.visibility_outlined,
                                                color: RC.fg(const Color(0xFF475569)),
                                                onTap: () => _showCustomerDetailsDialog(c),
                                              ),
                                              const SizedBox(width: 6),
                                              _buildActionBtn(
                                                icon: Icons.edit_outlined,
                                                color: RC.fg(const Color(0xFF475569)),
                                                onTap: () => _showAddCustomerDialog(existing: c),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: surfaces.hairline)),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 10,
              children: [
                Text(
                  AppStrings.trParams('showing_of', _lang, {
                    'shown': _d(pagedList.length),
                    'total': _d(list.length),
                    'unit': AppStrings.tr('nav_customers', _lang),
                  }),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: surfaces.textSecondary,
                  ),
                ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildPageNavBtn(
                        icon: isRtl ? Icons.chevron_right_rounded : Icons.chevron_left_rounded,
                        onTap: page > 1 ? () => _setPage(page - 1) : null,
                      ),
                      const SizedBox(width: 4),
                      for (final p in _visiblePageNumbers(page, totalPages)) ...[
                        if (p == -1)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Text(
                              '…',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: surfaces.textTertiary,
                              ),
                            ),
                          )
                        else ...[
                          _buildPageNumberBtn(page: p, active: page == p),
                          const SizedBox(width: 4),
                        ],
                      ],
                      _buildPageNavBtn(
                        icon: isRtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded,
                        onTap: page < totalPages ? () => _setPage(page + 1) : null,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<int> _visiblePageNumbers(int current, int total) {
    if (total <= 7) return [for (var i = 1; i <= total; i++) i];
    final pages = <int>{1, total, current};
    for (var i = current - 1; i <= current + 1; i++) {
      if (i > 1 && i < total) pages.add(i);
    }
    final sorted = pages.toList()..sort();
    final out = <int>[];
    for (var i = 0; i < sorted.length; i++) {
      if (i > 0 && sorted[i] - sorted[i - 1] > 1) out.add(-1);
      out.add(sorted[i]);
    }
    return out;
  }

  Widget _buildStatusBadge(bool isActive) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: isActive ? RC.bg(const Color(0xFFDCFCE7)) : RC.bg(const Color(0xFFFEE2E2)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        tx(isActive ? AppStrings.tr('active', _lang) : AppStrings.tr('inactive', _lang)),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          color: isActive ? RC.bg(const Color(0xFF16A34A)) : RC.bg(const Color(0xFFDC2626)),
        ),
      ),
    );
  }

  Widget _buildPageNumberBtn({required int page, required bool active}) {
    return InkWell(
      onTap: () => _setPage(page),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: active ? RC.bg(const Color(0xFFEA580C)) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Center(
          child: Text(
            tx('$page'),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: active ? Colors.white : RC.fg(const Color(0xFF64748B)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPageNavBtn({required IconData icon, VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 36,
        height: 36,
        decoration: const BoxDecoration(
          color: Colors.transparent,
          borderRadius: BorderRadius.all(Radius.circular(8)),
        ),
        child: Center(
          child: Icon(
            icon,
            size: 18,
            color: onTap == null ? RC.fg(const Color(0xFFCBD5E1)) : RC.fg(const Color(0xFF64748B)),
          ),
        ),
      ),
    );
  }

  TextStyle get _headerStyle => TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w800,
    color: AdminSurfaces.of(context).textSecondary,
  );
}

/// Custom painter for the New Customers curved area line chart (live values)
class _CustomersChartPainter extends CustomPainter {
  final List<int> values;
  final int yMax;
  final Color gridColor;

  _CustomersChartPainter({
    required this.values,
    required this.yMax,
    required this.gridColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.0;

    for (int i = 0; i <= 4; i++) {
      final y = size.height * (i / 4.0);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    if (values.isEmpty || yMax <= 0) return;

    final points = <Offset>[];
    for (int i = 0; i < values.length; i++) {
      final x = values.length == 1
          ? size.width / 2
          : size.width * (i / (values.length - 1));
      final ratio = (values[i] / yMax).clamp(0.0, 1.0);
      final y = size.height * (1.0 - ratio);
      points.add(Offset(x, y));
    }

    final linePath = Path();
    linePath.moveTo(points[0].dx, points[0].dy);

    for (int i = 0; i < points.length - 1; i++) {
      final p0 = points[i];
      final p1 = points[i + 1];
      final midX = (p0.dx + p1.dx) / 2;
      linePath.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
    }

    final areaPath = Path.from(linePath);
    areaPath.lineTo(size.width, size.height);
    areaPath.lineTo(0, size.height);
    areaPath.close();

    final gradient = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        RC.bg(Color(0xFF0D9488)).withValues(alpha: 0.35),
        RC.bg(Color(0xFF0D9488)).withValues(alpha: 0.02),
      ],
    );

    final areaPaint = Paint()
      ..shader = gradient.createShader(Rect.fromLTWH(0, 0, size.width, size.height))
      ..style = PaintingStyle.fill;

    canvas.drawPath(areaPath, areaPaint);

    final linePaint = Paint()
      ..color = RC.bg(Color(0xFF0D9488))
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawPath(linePath, linePaint);

    final dotPaint = Paint()..color = RC.bg(Color(0xFF0D9488));
    final dotWhite = Paint()..color = RC.bg(Colors.white);

    for (final pt in points) {
      canvas.drawCircle(pt, 4.0, dotPaint);
      canvas.drawCircle(pt, 2.0, dotWhite);
    }
  }

  @override
  bool shouldRepaint(covariant _CustomersChartPainter oldDelegate) {
    return oldDelegate.values != values ||
        oldDelegate.yMax != yMax ||
        oldDelegate.gridColor != gridColor;
  }
}
