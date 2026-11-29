import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/api/api_client.dart';
import '../core/iraq_phone_formatter.dart';
import '../core/theme/admin_breakpoints.dart';
import '../core/theme/app_theme.dart';
import '../widgets/admin_top_header.dart';
import '../widgets/bulk_delete_bar.dart';
import '../rega_i18n.dart';
import '../rega_colors.dart';
/// Dedicated page to create / edit / deactivate admin accounts.
/// Single role only: `admin` (ئەدمین).
class AdminStaffScreen extends StatefulWidget {
  final ApiClient api;
  final String lang;

  const AdminStaffScreen({
    super.key,
    required this.api,
    required this.lang,
  });

  @override
  State<AdminStaffScreen> createState() => _AdminStaffScreenState();
}

class _AdminStaffScreenState extends State<AdminStaffScreen> {
  List<Map<String, dynamic>> _staff = [];
  bool _loading = true;
  final _searchCtrl = TextEditingController();
  String _activeFilter = 'all';
  bool _selectionMode = false;
  final Set<int> _selectedIds = {};
  bool _bulkBusy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await widget.api.getAdminStaff(
        search: _searchCtrl.text.trim().isEmpty ? null : _searchCtrl.text.trim(),
        role: 'admin',
      );
      if (!mounted) return;
      setState(() {
        _staff = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _selectedIds.removeWhere(
          (id) => !_staff.any((s) => s['id'] == id),
        );
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      _snack(e.toString(), error: true);
    }
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(tx(msg)),
        backgroundColor: error ? RC.bg(Color(0xFFDC2626)) : RC.bg(Color(0xFF16A34A)),
      ),
    );
  }

  List<int> get _staffIds => _staff.map((s) => s['id']).whereType<int>().toList();

  List<Map<String, dynamic>> get _visibleStaff {
    return _staff.where((s) {
      final active = s['is_active'] != false;
      if (_activeFilter == 'active') return active;
      if (_activeFilter == 'inactive') return !active;
      return true;
    }).toList();
  }

  TextStyle get _headerStyle => TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w900,
        color: AdminSurfaces.of(context).textTertiary,
      );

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

  void _selectAllStaff() {
    setState(() => _selectedIds
      ..clear()
      ..addAll(_staffIds));
  }

  void _toggleStaffSelected(int id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  Future<void> _bulkDeleteStaff({required bool deleteAll}) async {
    final ids = deleteAll ? _staffIds : _selectedIds.toList();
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
      deleteOne: widget.api.deleteAdminStaff,
    );
    if (!mounted) return;
    setState(() {
      _bulkBusy = false;
      _selectionMode = false;
      _selectedIds.clear();
    });
    _snack(
      BulkDeleteActions.resultMessage(widget.lang, result),
      error: result.failed > 0 && result.ok == 0,
    );
    await _load();
  }

  Future<void> _confirmDelete(Map<String, dynamic> staff) async {
    final id = staff['id'] as int;
    final name = staff['name']?.toString() ?? '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        insetPadding: AdminBreakpoints.dialogInset(ctx),
        contentPadding: AdminBreakpoints.dialogContentPadding(ctx),
        actionsOverflowButtonSpacing: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(tx('سڕینەوەی ئەدمین؟'), style: TextStyle(fontWeight: FontWeight.w900)),
        content: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: AdminBreakpoints.dialogWidth(ctx, max: 420),
            maxHeight: AdminBreakpoints.dialogContentMaxHeight(ctx, max: 280),
          ),
          child: SingleChildScrollView(
            child: Text(tx('دڵنیایت دەتەوێت هەژماری «$name» بسڕیتەوە؟ ئەم کارە ناگەڕێتەوە.')),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tx('پاشگەزبوونەوە'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: RegaColors.crimson,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tx('سڕینەوە')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.deleteAdminStaff(id);
      await _load();
      _snack('هەژماری ئەدمین سڕایەوە ✅');
    } catch (e) {
      _snack(e.toString(), error: true);
    }
  }

  void _showEditor({Map<String, dynamic>? existing}) {
    final isEdit = existing != null;
    final nameCtrl = TextEditingController(text: existing?['name']?.toString() ?? '');
    final phoneCtrl = TextEditingController(text: existing?['phone']?.toString() ?? '');
    final emailCtrl = TextEditingController(text: existing?['email']?.toString() ?? '');
    final passwordCtrl = TextEditingController();
    bool isActive = existing?['is_active'] != false;
    bool saving = false;
    bool obscurePassword = true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final dialogSurfaces = AdminSurfaces.of(ctx);
          return AlertDialog(
          insetPadding: AdminBreakpoints.dialogInset(ctx),
          contentPadding: AdminBreakpoints.dialogContentPadding(ctx),
          actionsOverflowButtonSpacing: 8,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text(
            tx(isEdit ? 'دەستکاریکردنی ئەدمین' : 'دروستکردنی هەژماری ئەدمین'),
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
          ),
          content: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: AdminBreakpoints.dialogWidth(ctx, max: 440),
              maxHeight: AdminBreakpoints.dialogContentMaxHeight(ctx, max: 520),
            ),
            child: SizedBox(
              width: AdminBreakpoints.dialogWidth(ctx, max: 440),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      decoration: InputDecoration(
                        labelText: tx('ناو *'),
                        filled: true,
                        fillColor: dialogSurfaces.inputFill,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: dialogSurfaces.hairline),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      textDirection: TextDirection.ltr,
                      textAlign: TextAlign.left,
                      inputFormatters: [IraqPhoneFormatter()],
                      decoration: InputDecoration(
                        labelText: tx('مۆبایل *'),
                        hintText: tx('0750 000 0000'),
                        filled: true,
                        fillColor: dialogSurfaces.inputFill,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: dialogSurfaces.hairline),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: tx('ئیمەیڵ *'),
                        hintText: tx('admin@example.com'),
                        filled: true,
                        fillColor: dialogSurfaces.inputFill,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: dialogSurfaces.hairline),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: passwordCtrl,
                      obscureText: obscurePassword,
                      decoration: InputDecoration(
                        labelText: txn(isEdit ? 'وشەی نهێنی نوێ (ئارەزوومەندانە)' : 'وشەی نهێنی *'),
                        filled: true,
                        fillColor: dialogSurfaces.inputFill,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: dialogSurfaces.hairline),
                        ),
                        suffixIcon: IconButton(
                          onPressed: () => setDialogState(() => obscurePassword = !obscurePassword),
                          icon: Icon(obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    InputDecorator(
                      decoration: InputDecoration(
                        labelText: tx('ڕۆڵ'),
                        filled: true,
                        fillColor: dialogSurfaces.inputFill,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: dialogSurfaces.hairline),
                        ),
                      ),
                      child: Text(
                        tx('ئەدمین'),
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: dialogSurfaces.textPrimary),
                      ),
                    ),
                    SwitchListTile(
                      value: isActive,
                      onChanged: (v) => setDialogState(() => isActive = v),
                      title: Text(tx('چالاک'), style: TextStyle(fontWeight: FontWeight.w800)),
                      contentPadding: EdgeInsets.zero,
                      activeThumbColor: RegaColors.orange,
                      activeTrackColor: RegaColors.orange.withValues(alpha: 0.25),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: Text(tx('پاشگەزبوونەوە')),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: RC.bg(Color(0xFFEA580C)),
                foregroundColor: RC.fg(Colors.white),
              ),
              onPressed: saving
                  ? null
                  : () async {
                      final name = nameCtrl.text.trim();
                      final phone = phoneCtrl.text.trim();
                      final email = emailCtrl.text.trim();
                      final pass = passwordCtrl.text.trim();
                      if (name.isEmpty || phone.isEmpty) {
                        _snack('ناو و مۆبایل پێویستن', error: true);
                        return;
                      }
                      if (email.isEmpty || !email.contains('@')) {
                        _snack('ئیمەیڵ پێویستە بۆ چوونە ژوورەوە', error: true);
                        return;
                      }
                      if (!isEdit && pass.isEmpty) {
                        _snack('وشەی نهێنی پێویستە', error: true);
                        return;
                      }
                      if (!isEdit && pass.length < 6) {
                        _snack('وشەی نهێنی لانیکەم ٦ پیت بێت', error: true);
                        return;
                      }
                      setDialogState(() => saving = true);
                      try {
                        final payload = <String, dynamic>{
                          'name': name,
                          'phone': phone,
                          'email': email,
                          'role': 'admin',
                          'is_active': isActive,
                          if (pass.isNotEmpty) 'password': pass,
                        };
                        if (isEdit) {
                          await widget.api.updateAdminStaff(existing['id'] as int, payload);
                        } else {
                          await widget.api.createAdminStaff(payload);
                        }
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _load();
                        _snack(
                          isEdit
                              ? 'ئەدمین نوێکرایەوە ✅'
                              : 'هەژماری ئەدمین دروستکرا — دەتوانیت بە ئیمەیڵ و وشەی نهێنی بچیتە ژوورەوە ✅',
                        );
                      } catch (e) {
                        setDialogState(() => saving = false);
                        _snack(e.toString(), error: true);
                      }
                    },
              child: Text(tx(isEdit ? 'پاشەکەوتکردن' : 'دروستکردن')),
            ),
          ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).brightness == Brightness.dark
        ? RC.bg(Color(0xFF94A3B8))
        : RC.bg(Color(0xFF64748B));
    final padH = AdminBreakpoints.pagePadH(context);

    return Directionality(
      textDirection: widget.lang == 'en' ? TextDirection.ltr : TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final phone = constraints.maxWidth < AdminBreakpoints.phone;
            final narrow = constraints.maxWidth < 800;

            final surfaces = AdminSurfaces.of(context);
            final title = Text(
              tx('هەژمارەکانی ئەدمین'),
              style: TextStyle(
                fontSize: phone ? 18 : 22,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
                color: surfaces.textPrimary,
              ),
            );

            final topActions = AdminTopBarRow(
              searchCtrl: _searchCtrl,
              hintText: tx('گەڕان...'),
              onSearchChanged: (_) {},
            );

            final headerRow = narrow
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(alignment: AlignmentDirectional.centerEnd, child: topActions),
                      const SizedBox(height: 10),
                      title,
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: title),
                      const SizedBox(width: 12),
                      Flexible(child: topActions),
                    ],
                  );

            final visible = _visibleStaff;

            final toolbar = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                BulkDeleteBar(
                  lang: widget.lang,
                  selectionMode: _selectionMode,
                  selectedCount: _selectedIds.length,
                  totalCount: _staff.length,
                  busy: _bulkBusy,
                  onToggleSelectionMode: _toggleSelectionMode,
                  onSelectAll: _selectAllStaff,
                  onClearSelection: _clearSelection,
                  onDeleteSelected: () => _bulkDeleteStaff(deleteAll: false),
                  onDeleteAll: () => _bulkDeleteStaff(deleteAll: true),
                  extraActions: [
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: RC.bg(Color(0xFFEA580C)),
                        foregroundColor: RC.fg(Colors.white),
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: _bulkBusy ? null : () => _showEditor(),
                      child: Text(tx('دروستکردنی ئەدمین'), style: const TextStyle(fontWeight: FontWeight.w900)),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                LayoutBuilder(
                  builder: (context, searchC) {
                    final searchWidth = phone ? searchC.maxWidth : 320.0;
                    return SizedBox(
                      width: searchWidth,
                      child: TextField(
                        controller: _searchCtrl,
                        onSubmitted: (_) => _load(),
                        decoration: InputDecoration(
                          hintText: tx('گەڕان بە ناو، مۆبایل یان ئیمەیڵ...'),
                          filled: true,
                          fillColor: surfaces.inputFill,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: surfaces.hairline),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: surfaces.hairline),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _activeFilterChip('all', 'هەموو'),
                    _activeFilterChip('active', 'چالاک'),
                    _activeFilterChip('inactive', 'ناچالاک'),
                  ],
                ),
              ],
            );

            return CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(padH, 16, padH, 14),
                  sliver: SliverToBoxAdapter(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1080),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            headerRow,
                            const SizedBox(height: 14),
                            toolbar,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (_loading)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(child: CircularProgressIndicator(color: RC.bg(Color(0xFFEA580C)))),
                  )
                else if (_staff.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: padH, vertical: 24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.group_off_rounded, size: 48, color: muted),
                            const SizedBox(height: 10),
                            Text(
                              tx('هیچ هەژماری ئەدمین نییە'),
                              textAlign: TextAlign.center,
                              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: AdminSurfaces.of(context).textPrimary),
                            ),
                            const SizedBox(height: 10),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: RC.bg(Color(0xFFEA580C)),
                                foregroundColor: RC.fg(Colors.white),
                                elevation: 0,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              onPressed: () => _showEditor(),
                              child: Text(tx('دروستکردنی یەکەم ئەدمین'), style: const TextStyle(fontWeight: FontWeight.w900)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else if (visible.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Text(
                        tx('هیچ ئەدمینێک لەم فلتەرەدا نییە'),
                        style: TextStyle(fontWeight: FontWeight.w800, color: muted),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(padH, 0, padH, 24),
                    sliver: SliverToBoxAdapter(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1080),
                          child: _buildStaffTableCard(visible, constraints.maxWidth),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _activeFilterChip(String value, String label) {
    final surfaces = AdminSurfaces.of(context);
    final selected = _activeFilter == value;
    return InkWell(
      onTap: () => setState(() => _activeFilter = value),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? RegaColors.orange.withValues(alpha: 0.1) : surfaces.chipFill,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? RegaColors.orange.withValues(alpha: 0.45) : surfaces.hairline,
          ),
        ),
        child: Text(
          tx(label),
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
            color: selected ? RegaColors.orange : surfaces.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBadge(bool isActive) {
    final surfaces = AdminSurfaces.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: isActive ? surfaces.successSoft : surfaces.dangerSoft,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        tx(isActive ? 'چالاک' : 'ناچالاک'),
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          color: isActive ? RC.bg(const Color(0xFF16A34A)) : RC.bg(const Color(0xFFDC2626)),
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

  Widget _buildStaffTableCard(List<Map<String, dynamic>> list, double viewportWidth) {
    final surfaces = AdminSurfaces.of(context);
    final useTable = viewportWidth >= 820;

    Widget rowActions(Map<String, dynamic> staff, int id, bool active) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildActionBtn(
            icon: Icons.edit_outlined,
            color: RC.fg(const Color(0xFF475569)),
            tooltip: tx('دەستکاری'),
            onTap: () => _showEditor(existing: staff),
          ),
          const SizedBox(width: 6),
          _buildActionBtn(
            icon: active ? Icons.toggle_on_rounded : Icons.toggle_off_rounded,
            color: active ? RC.fg(const Color(0xFF16A34A)) : RC.fg(const Color(0xFF94A3B8)),
            tooltip: txn(active ? 'ناچالاککردن' : 'چالاککردن'),
            onTap: () async {
              try {
                await widget.api.toggleAdminStaffActive(id);
                await _load();
                _snack('دۆخی هەژمار نوێکرایەوە');
              } catch (e) {
                _snack(e.toString(), error: true);
              }
            },
          ),
          const SizedBox(width: 6),
          _buildActionBtn(
            icon: Icons.delete_outline_rounded,
            color: RC.fg(const Color(0xFFDC2626)),
            tooltip: tx('سڕینەوە'),
            onTap: () => _confirmDelete(staff),
          ),
        ],
      );
    }

    Widget mobileCard(Map<String, dynamic> staff) {
      final id = staff['id'] as int;
      final active = staff['is_active'] != false;
      final selected = _selectedIds.contains(id);
      final email = staff['email']?.toString() ?? '';
      return Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: surfaces.cardDecoration(radius: 14).copyWith(
          border: Border.all(
            color: selected ? RegaColors.orange : surfaces.hairline,
            width: selected ? 2 : 1,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: _selectionMode ? () => _toggleStaffSelected(id) : null,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      if (_selectionMode)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: BulkSelectBadge(
                            selected: selected,
                            onChanged: (_) => _toggleStaffSelected(id),
                          ),
                        ),
                      Expanded(
                        child: Text(
                          tx(staff['name']?.toString() ?? ''),
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: surfaces.textPrimary),
                        ),
                      ),
                      _buildStatusBadge(active),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      tx(staff['phone']?.toString() ?? ''),
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: surfaces.textSecondary),
                    ),
                  ),
                  if (email.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        tx(email),
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: surfaces.textTertiary),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Align(alignment: AlignmentDirectional.centerEnd, child: rowActions(staff, id, active)),
                ],
              ),
            ),
          ),
        ),
      );
    }

    if (!useTable) {
      return Column(children: list.map(mobileCard).toList());
    }

    return Container(
      decoration: surfaces.cardDecoration(),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: surfaces.mutedFill,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
              border: Border(bottom: BorderSide(color: surfaces.hairline)),
            ),
            child: Row(
              children: [
                SizedBox(width: 44, child: Text(tx('ID'), style: _headerStyle)),
                const SizedBox(width: 8),
                Expanded(flex: 3, child: Text(tx('ناو'), style: _headerStyle)),
                const SizedBox(width: 8),
                Expanded(flex: 3, child: Text(tx('مۆبایل'), style: _headerStyle)),
                const SizedBox(width: 8),
                Expanded(flex: 4, child: Text(tx('ئیمەیڵ'), style: _headerStyle)),
                const SizedBox(width: 8),
                SizedBox(width: 88, child: Center(child: Text(tx('دۆخ'), style: _headerStyle))),
                const SizedBox(width: 8),
                SizedBox(width: 118, child: Text(tx('کردار'), textAlign: TextAlign.end, style: _headerStyle)),
              ],
            ),
          ),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: list.length,
            separatorBuilder: (_, __) => Divider(height: 1, color: surfaces.hairline),
            itemBuilder: (context, index) {
              final staff = list[index];
              final id = staff['id'] as int;
              final active = staff['is_active'] != false;
              final selected = _selectedIds.contains(id);
              final email = staff['email']?.toString() ?? '';
              return Material(
                color: selected ? RegaColors.orange.withValues(alpha: 0.08) : Colors.transparent,
                child: InkWell(
                  onTap: _selectionMode ? () => _toggleStaffSelected(id) : null,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                    child: Row(
                      children: [
                        if (_selectionMode)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 8),
                            child: BulkSelectBadge(
                              selected: selected,
                              onChanged: (_) => _toggleStaffSelected(id),
                            ),
                          ),
                        SizedBox(
                          width: 44,
                          child: Text(
                            tx('#$id'),
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: surfaces.textSecondary),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 3,
                          child: Text(
                            tx(staff['name']?.toString() ?? ''),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: surfaces.textPrimary),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 3,
                          child: Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              tx(staff['phone']?.toString() ?? ''),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: surfaces.textPrimary),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 4,
                          child: Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              tx(email),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: surfaces.textSecondary),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(width: 88, child: Center(child: _buildStatusBadge(active))),
                        const SizedBox(width: 8),
                        SizedBox(width: 118, child: rowActions(staff, id, active)),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
