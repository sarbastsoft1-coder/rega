import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../core/api/api_client.dart';
import '../core/localization/app_strings.dart';
import '../core/services/media_pick_service.dart';
import '../core/theme/admin_breakpoints.dart';
import '../core/theme/app_theme.dart';
import '../widgets/bulk_delete_bar.dart';
import '../widgets/common_widgets.dart';

import '../rega_i18n.dart';
import '../rega_colors.dart';
/// Admin CRUD for in-store menu category chips (ڕووکاری فرۆشگا):
/// select home category + store, primary image + secondary (chip) image.
class StoreMenuCategoriesScreen extends StatefulWidget {
  final ApiClient api;
  final String lang;

  const StoreMenuCategoriesScreen({
    super.key,
    required this.api,
    required this.lang,
  });

  @override
  State<StoreMenuCategoriesScreen> createState() => _StoreMenuCategoriesScreenState();
}

class _StoreMenuCategoriesScreenState extends State<StoreMenuCategoriesScreen> {
  bool _loading = true;
  String? _error;
  List<dynamic> _rows = [];
  List<dynamic> _stores = [];
  List<dynamic> _homeCategories = [];
  int? _storeFilter;
  int? _homeCategoryFilter;
  final _searchCtrl = TextEditingController();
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
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        widget.api.getStoreCategories(
          storeId: _storeFilter,
          categoryId: _homeCategoryFilter,
          search: _searchCtrl.text.trim().isEmpty ? null : _searchCtrl.text.trim(),
        ),
        widget.api.getStores(),
        widget.api.getCategories(),
      ]);
      if (!mounted) return;
      // Same home parts as customer app / Add Vendor (active + featured_home).
      final rawCats = results[2] as List<dynamic>;
      final active = rawCats
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .where((c) => c['is_active'] != false && c['is_active'] != 0)
          .toList();
      final featured = active
          .where((c) => c['is_featured_home'] == true || c['is_featured_home'] == 1)
          .toList();
      final homeCats = (featured.isNotEmpty ? featured : active)
        ..sort((a, b) =>
            ((a['sort_order'] as num?)?.toInt() ?? 0)
                .compareTo((b['sort_order'] as num?)?.toInt() ?? 0));
      setState(() {
        _rows = results[0];
        _stores = results[1];
        _homeCategories = homeCats;
        _selectedIds.removeWhere(
          (id) => !_rows.any((r) => (r as Map)['id'] == id),
        );
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showSnack(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(tx(msg)),
        backgroundColor: error ? RegaColors.crimson : RegaColors.emeraldDark,
      ),
    );
  }

  Future<({String name, Uint8List bytes})?> _pickCompressedImage() {
    return MediaPickService.pickImageForUpload();
  }

  List<dynamic> _storesForHomeCategory(int? homeCategoryId) {
    if (homeCategoryId == null) return _stores;
    return _stores.where((s) {
      final m = s as Map<String, dynamic>;
      return m['category_id'] == homeCategoryId ||
          (m['category'] is Map && (m['category'] as Map)['id'] == homeCategoryId);
    }).toList();
  }

  Future<void> _moveRow(int index, int delta) async {
    final newIndex = index + delta;
    if (newIndex < 0 || newIndex >= _rows.length) return;
    final list = List<Map<String, dynamic>>.from(
      _rows.map((e) => Map<String, dynamic>.from(e as Map)),
    );
    final item = list.removeAt(index);
    list.insert(newIndex, item);
    final orderedIds = list.map((c) => c['id'] as int).toList();
    try {
      await widget.api.reorderStoreCategories(orderedIds);
      if (!mounted) return;
      setState(() => _rows = list);
      _showSnack('ڕیزبەندی بەشەکان نوێکرایەوە');
    } catch (e) {
      _showSnack(e.toString(), error: true);
    }
  }

  List<int> get _rowIds => _rows.map((r) => (r as Map)['id']).whereType<int>().toList();

  String _d(dynamic v) => AppStrings.digits(v, widget.lang);

  int get _kpiTotalSections => _rows.length;

  int get _kpiTotalProductsInSections => _rows.fold<int>(
        0,
        (sum, r) => sum + (((r as Map)['products_count'] as num?)?.toInt() ?? 0),
      );

  int get _kpiWithPrimaryImage => _rows
      .where((r) => ((r as Map)['image_url']?.toString() ?? '').isNotEmpty)
      .length;

  int get _kpiWithSecondaryImage => _rows
      .where((r) => ((r as Map)['secondary_image_url']?.toString() ?? '').isNotEmpty)
      .length;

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

  void _selectAllRows() {
    setState(() => _selectedIds
      ..clear()
      ..addAll(_rowIds));
  }

  void _toggleRowSelected(int id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  Future<void> _bulkDeleteRows({required bool deleteAll}) async {
    final ids = deleteAll ? _rowIds : _selectedIds.toList();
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
      deleteOne: widget.api.deleteStoreCategory,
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
    await _load();
  }

  void _confirmDelete(Map<String, dynamic> row) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        insetPadding: AdminBreakpoints.dialogInset(ctx),
        contentPadding: AdminBreakpoints.dialogContentPadding(ctx),
        actionsOverflowButtonSpacing: 8,
        title: Text(
          tx('سڕینەوەی ${row['name_ku']}'),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        content: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: AdminBreakpoints.dialogWidth(ctx, max: 420),
            maxHeight: AdminBreakpoints.dialogContentMaxHeight(ctx, max: 260),
          ),
          child: SingleChildScrollView(
            child: Text(
              tx('ئایا دڵنیایت؟ ${(row['products_count'] ?? 0)} بەرهەم لەم بەشەدا هەیە.'),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(AppStrings.tr('cancel', widget.lang)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: RegaColors.crimson,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await widget.api.deleteStoreCategory(row['id'] as int);
                _showSnack('بەشی مێنیو سڕایەوە');
                _load();
              } catch (e) {
                _showSnack(e.toString(), error: true);
              }
            },
            child: Text(AppStrings.tr('delete', widget.lang)),
          ),
        ],
      ),
    );
  }

  void _showDialog({Map<String, dynamic>? existing}) {
    final isEdit = existing != null;
    final kuCtrl = TextEditingController(text: existing?['name_ku']?.toString() ?? '');
    final arCtrl = TextEditingController(text: existing?['name_ar']?.toString() ?? '');
    final enCtrl = TextEditingController(text: existing?['name_en']?.toString() ?? '');
    final imgCtrl = TextEditingController(text: existing?['image_url']?.toString() ?? '');
    final secImgCtrl = TextEditingController(text: existing?['secondary_image_url']?.toString() ?? '');
    final orderCtrl = TextEditingController(
      text: (existing?['sort_order'] ?? (_rows.length + 1)).toString(),
    );

    final existingStore = existing?['store'] as Map<String, dynamic>?;
    int? homeCategoryId = existingStore?['category_id'] as int? ??
        (existingStore?['category'] is Map
            ? (existingStore!['category'] as Map)['id'] as int?
            : null) ??
        _homeCategoryFilter;
    int? storeId = existing?['store_id'] as int? ??
        existingStore?['id'] as int? ??
        _storeFilter;

    ({String name, Uint8List bytes})? pendingPrimary;
    ({String name, Uint8List bytes})? pendingSecondary;
    var saving = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final storeChoices = _storesForHomeCategory(homeCategoryId);
          if (storeId != null &&
              storeChoices.every((s) => (s as Map)['id'] != storeId)) {
            storeId = storeChoices.isNotEmpty
                ? (storeChoices.first as Map)['id'] as int
                : null;
          }

          Widget imageBox({
            required String label,
            required TextEditingController ctrl,
            required ({String name, Uint8List bytes})? pending,
            required VoidCallback onPick,
          }) {
            final preview = ctrl.text.trim();
            final resolved =
                preview.isEmpty ? '' : widget.api.resolveMediaUrl(preview);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(tx(label), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 180),
                    child: AspectRatio(
                      aspectRatio: 1.6,
                      child: pending != null
                          ? Image.memory(pending.bytes, fit: BoxFit.cover)
                          : resolved.isNotEmpty
                              ? Image.network(
                                  resolved,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => _placeholder(label),
                                )
                              : _placeholder(label),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: saving ? null : onPick,
                  icon: const Icon(Icons.photo_library_rounded, size: 18),
                  label: Text(
                    tx('هەڵبژاردنی وێنە (+compress)'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: ctrl,
                  onChanged: (_) => setDialogState(() {}),
                  decoration: InputDecoration(
                    labelText: tx('یان بەستەری وێنە'),
                    hintText: tx('https://...'),
                  ),
                ),
              ],
            );
          }

          return AlertDialog(
            insetPadding: AdminBreakpoints.dialogInset(ctx),
            contentPadding: AdminBreakpoints.dialogContentPadding(ctx),
            actionsOverflowButtonSpacing: 8,
            title: Text(
              tx(isEdit ? 'دەستکاری بەشی مێنیو / چیپ' : 'زیادکردنی بەشی مێنیو (چیپ)'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            content: SizedBox(
              width: AdminBreakpoints.dialogWidth(ctx, max: 520),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: AdminBreakpoints.dialogContentMaxHeight(ctx, max: 580),
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        tx('ئەم بەشانە لە ڕووکاری فرۆشگا (چیپ بار) و گریدی بابەتەکان دەردەکەون. '
                        'وێنەی سەرەکی بۆ کارتی گەورە، وێنەی دووەم (sec) بۆ ئایکۆنی چیپ.'),
                        style: TextStyle(fontSize: 12, color: RC.fg(Colors.black54)),
                      ),
                      const SizedBox(height: 14),
                      DropdownButtonFormField<int?>(
                        isExpanded: true,
                        initialValue: homeCategoryId,
                        decoration: InputDecoration(
                          labelText: tx('بەشی سەرەکی ئەپ (فلتەر / هەڵبژاردن)'),
                        ),
                        items: [
                          DropdownMenuItem<int?>(
                            value: null,
                            child: Text(
                              tx('هەموو بەشەکان'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          ..._homeCategories.map((c) {
                            final m = c as Map<String, dynamic>;
                            return DropdownMenuItem<int?>(
                              value: m['id'] as int,
                              child: Text(
                                tx(m['name_ku']?.toString() ?? ''),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }),
                        ],
                        onChanged: (v) => setDialogState(() {
                          homeCategoryId = v;
                          final choices = _storesForHomeCategory(v);
                          if (storeId == null ||
                              choices.every((s) => (s as Map)['id'] != storeId)) {
                            storeId = choices.isNotEmpty
                                ? (choices.first as Map)['id'] as int
                                : null;
                          }
                        }),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<int?>(
                        isExpanded: true,
                        initialValue: storeId,
                        decoration: InputDecoration(
                          labelText: tx('فرۆشگا *'),
                        ),
                        items: storeChoices.map((s) {
                          final m = s as Map<String, dynamic>;
                          return DropdownMenuItem<int?>(
                            value: m['id'] as int,
                            child: Text(
                              tx(m['name_ku']?.toString() ?? ''),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                        onChanged: isEdit
                            ? (v) => setDialogState(() => storeId = v)
                            : (v) => setDialogState(() => storeId = v),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: kuCtrl,
                        decoration: InputDecoration(
                          labelText: tx('ناوی بەش / چیپ (کوردی) *'),
                          hintText: tx('نموونە: گریل و کەباب'),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: arCtrl,
                        decoration: InputDecoration(labelText: tx('ناو (عەرەبی)')),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: enCtrl,
                        decoration: InputDecoration(
                          labelText: AppStrings.tr('name_en_field', widget.lang),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: orderCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: tx('ڕیزبەندی')),
                      ),
                      const SizedBox(height: 16),
                      imageBox(
                        label: tx('وێنەی سەرەکی (کارتی بابەت)'),
                        ctrl: imgCtrl,
                        pending: pendingPrimary,
                        onPick: () async {
                          final picked = await _pickCompressedImage();
                          if (picked == null) return;
                          setDialogState(() => pendingPrimary = picked);
                        },
                      ),
                      const SizedBox(height: 16),
                      imageBox(
                        label: tx('وێنەی دووەم / Sec image (ئایکۆنی چیپ)'),
                        ctrl: secImgCtrl,
                        pending: pendingSecondary,
                        onPick: () async {
                          final picked = await _pickCompressedImage();
                          if (picked == null) return;
                          setDialogState(() => pendingSecondary = picked);
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx),
                child: Text(AppStrings.tr('cancel', widget.lang)),
              ),
              ElevatedButton(
                onPressed: saving
                    ? null
                    : () async {
                        if (kuCtrl.text.trim().isEmpty) {
                          _showSnack('ناوی بەش پێویستە', error: true);
                          return;
                        }
                        if (storeId == null) {
                          _showSnack('تکایە فرۆشگا هەڵبژێرە', error: true);
                          return;
                        }
                        setDialogState(() => saving = true);
                        try {
                          String? imageUrl =
                              imgCtrl.text.trim().isEmpty ? null : imgCtrl.text.trim();
                          String? secUrl = secImgCtrl.text.trim().isEmpty
                              ? null
                              : secImgCtrl.text.trim();
                          if (pendingPrimary != null) {
                            final up = await widget.api
                                .uploadMedia(pendingPrimary!.bytes, pendingPrimary!.name);
                            imageUrl = up['url']?.toString() ?? imageUrl;
                          }
                          if (pendingSecondary != null) {
                            final up = await widget.api.uploadMedia(
                              pendingSecondary!.bytes,
                              pendingSecondary!.name,
                            );
                            secUrl = up['url']?.toString() ?? secUrl;
                          }
                          final payload = <String, dynamic>{
                            'name_ku': kuCtrl.text.trim(),
                            'name_ar': arCtrl.text.trim().isEmpty
                                ? kuCtrl.text.trim()
                                : arCtrl.text.trim(),
                            'name_en': enCtrl.text.trim().isEmpty
                                ? kuCtrl.text.trim()
                                : enCtrl.text.trim(),
                            'sort_order':
                                int.tryParse(orderCtrl.text.trim()) ?? (_rows.length + 1),
                            if (imageUrl != null) 'image_url': imageUrl,
                            if (secUrl != null) 'secondary_image_url': secUrl,
                          };
                          if (isEdit) {
                            if (storeId != existing['store_id']) {
                              payload['store_id'] = storeId;
                            }
                            await widget.api
                                .updateStoreCategory(existing['id'] as int, payload);
                          } else {
                            await widget.api.addStoreCategory(storeId!, payload);
                          }
                          if (ctx.mounted) Navigator.pop(ctx);
                          _showSnack(isEdit ? 'بەش نوێکرایەوە ✅' : 'بەشی مێنیو زیادکرا ✅');
                          _load();
                        } catch (e) {
                          setDialogState(() => saving = false);
                          _showSnack(e.toString(), error: true);
                        }
                      },
                child: saving
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : Text(AppStrings.tr('save', widget.lang)),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _placeholder(String label) {
    return Container(
      color: RC.bg(Color(0xFFF1F5F9)),
      padding: const EdgeInsets.all(12),
      alignment: Alignment.center,
      child: Text(
        tx(label),
        textAlign: TextAlign.center,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: RC.fg(Colors.black45), fontWeight: FontWeight.w700),
      ),
    );
  }

  Widget _thumb(String? url, {double size = 52}) {
    final resolved = url == null || url.isEmpty ? '' : widget.api.resolveMediaUrl(url);
    return ClipRRect(
      borderRadius: BorderRadius.circular(11),
      child: SizedBox(
        width: size,
        height: size,
        child: resolved.isEmpty
            ? Container(
                color: AdminSurfaces.of(context).chipFill,
                child: Icon(Icons.image_outlined, size: size * 0.38, color: RC.fg(const Color(0xFF94A3B8))),
              )
            : Image.network(
                resolved,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  color: AdminSurfaces.of(context).chipFill,
                  child: Icon(Icons.broken_image_outlined, size: size * 0.35, color: RC.fg(const Color(0xFF94A3B8))),
                ),
              ),
      ),
    );
  }

  Widget _buildSectionsKpiRow() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final pad = AdminBreakpoints.pagePadH(context);
        final screenW = MediaQuery.sizeOf(context).width;
        final width = constraints.maxWidth.isFinite && constraints.maxWidth > 0
            ? constraints.maxWidth
            : (screenW - pad * 2).clamp(280.0, screenW);
        final gap = adminKpiGap(width);
        final cols = adminKpiCols(width);
        final cardW = AdminBreakpoints.cardWidth(width, cols, gap);

        Widget cell({
          required String title,
          required String value,
          required IconData icon,
          required Color iconBg,
          required Color iconColor,
        }) {
          return SizedBox(
            width: cardW,
            child: AdminKpiTile(
              title: title,
              value: value,
              icon: icon,
              iconBg: iconBg,
              iconColor: iconColor,
            ),
          );
        }

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            cell(
              title: tx('بەشەکانی مێنیو'),
              value: _d(_kpiTotalSections),
              icon: Icons.restaurant_menu_rounded,
              iconBg: RC.bg(const Color(0xFFFFEDD5)),
              iconColor: RC.fg(const Color(0xFFEA580C)),
            ),
            cell(
              title: tx('بەرهەمەکان'),
              value: _d(_kpiTotalProductsInSections),
              icon: Icons.fastfood_outlined,
              iconBg: RC.bg(const Color(0xFFDCFCE7)),
              iconColor: RC.fg(const Color(0xFF16A34A)),
            ),
            cell(
              title: tx('وێنەی سەرەکی'),
              value: _d(_kpiWithPrimaryImage),
              icon: Icons.photo_outlined,
              iconBg: RC.bg(const Color(0xFFEFF6FF)),
              iconColor: RC.fg(const Color(0xFF2563EB)),
            ),
            cell(
              title: tx('وێنەی چیپ (Sec)'),
              value: _d(_kpiWithSecondaryImage),
              icon: Icons.style_outlined,
              iconBg: RC.bg(const Color(0xFFFFEDD5)),
              iconColor: RC.fg(const Color(0xFFEA580C)),
            ),
          ],
        );
      },
    );
  }

  Widget _buildDropdownPill({
    required int? value,
    required List<DropdownMenuItem<int?>> items,
    required ValueChanged<int?> onChanged,
  }) {
    final surfaces = AdminSurfaces.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 40),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: surfaces.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: RC.bg(const Color(0xFFE2E8F0))),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int?>(
          value: value,
          isExpanded: true,
          isDense: true,
          icon: Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: RC.fg(const Color(0xFF64748B))),
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: surfaces.textPrimary,
          ),
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _buildFilterBar() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final gap = 12.0;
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
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: RC.fg(const Color(0xFF64748B)),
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
              label: tx('گەڕان'),
              child: TextField(
                controller: _searchCtrl,
                onSubmitted: (_) => _load(),
                decoration: InputDecoration(
                  hintText: tx('گەڕان…'),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
            filterField(
              label: tx('بەشی سەرەکی ئەپ'),
              child: _buildDropdownPill(
                value: _homeCategoryFilter,
                items: [
                  DropdownMenuItem<int?>(
                    value: null,
                    child: Text(tx('هەموو'), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  ..._homeCategories.map((c) {
                    final m = c as Map<String, dynamic>;
                    return DropdownMenuItem<int?>(
                      value: m['id'] as int,
                      child: Text(
                        tx(m['name_ku']?.toString() ?? ''),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }),
                ],
                onChanged: (v) {
                  setState(() {
                    _homeCategoryFilter = v;
                    _storeFilter = null;
                  });
                  _load();
                },
              ),
            ),
            filterField(
              label: tx('فرۆشگا'),
              child: _buildDropdownPill(
                value: _storeFilter,
                items: [
                  DropdownMenuItem<int?>(
                    value: null,
                    child: Text(tx('هەموو فرۆشگاکان'), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  ..._storesForHomeCategory(_homeCategoryFilter).map((s) {
                    final m = s as Map<String, dynamic>;
                    return DropdownMenuItem<int?>(
                      value: m['id'] as int,
                      child: Text(
                        tx(m['name_ku']?.toString() ?? ''),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }),
                ],
                onChanged: (v) {
                  setState(() => _storeFilter = v);
                  _load();
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _imageBadge({required String label, required bool present, Color? accent}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: present
            ? (accent ?? RC.bg(const Color(0xFFFFEDD5)))
            : AdminSurfaces.of(context).chipFill,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        tx(label),
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          color: present
              ? RC.fg(const Color(0xFFEA580C))
              : AdminSurfaces.of(context).textTertiary,
        ),
      ),
    );
  }

  Widget _buildSectionRowCard(Map<String, dynamic> row, int index) {
    final surfaces = AdminSurfaces.of(context);
    final rowId = row['id'] as int?;
    final selected = rowId != null && _selectedIds.contains(rowId);
    final store = row['store'] as Map<String, dynamic>?;
    final homeCat = store?['category'] as Map<String, dynamic>?;
    final hasPrimary = (row['image_url']?.toString() ?? '').isNotEmpty;
    final hasSecondary = (row['secondary_image_url']?.toString() ?? '').isNotEmpty;

    final actionButtons = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _actionIconButton(
          tooltip: tx('بەرەو سەرەوە'),
          icon: Icons.arrow_upward_rounded,
          onPressed: index == 0 ? null : () => _moveRow(index, -1),
        ),
        _actionIconButton(
          tooltip: tx('بەرەو خوارەوە'),
          icon: Icons.arrow_downward_rounded,
          onPressed: index >= _rows.length - 1 ? null : () => _moveRow(index, 1),
        ),
        _actionIconButton(
          icon: Icons.edit_outlined,
          onPressed: () => _showDialog(existing: row),
        ),
        _actionIconButton(
          icon: Icons.delete_outline,
          iconColor: RC.fg(const Color(0xFFDC2626)),
          onPressed: () => _confirmDelete(row),
        ),
      ],
    );

    return Material(
      color: selected ? RC.bg(const Color(0xFFEA580C)).withValues(alpha: 0.06) : Colors.transparent,
      child: InkWell(
        onTap: _selectionMode && rowId != null ? () => _toggleRowSelected(rowId) : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: surfaces.hairline)),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 580;
              final content = Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_selectionMode && rowId != null)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: BulkSelectBadge(
                        selected: selected,
                        onChanged: (_) => _toggleRowSelected(rowId),
                      ),
                    ),
                  _thumb(row['image_url']?.toString()),
                  const SizedBox(width: 8),
                  _thumb(row['secondary_image_url']?.toString()),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tx(row['name_ku']?.toString() ?? ''),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          tx([
                            if (homeCat?['name_ku'] != null) homeCat!['name_ku'].toString(),
                            if (store?['name_ku'] != null) store!['name_ku'].toString(),
                            '${row['products_count'] ?? 0} بەرهەم',
                            '#${row['sort_order'] ?? index + 1}',
                          ].where((s) => s.isNotEmpty).join(' • ')),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: surfaces.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            _imageBadge(
                              label: tx('سەرەکی'),
                              present: hasPrimary,
                              accent: RC.bg(const Color(0xFFFFEDD5)),
                            ),
                            _imageBadge(
                              label: tx('Sec'),
                              present: hasSecondary,
                              accent: RC.bg(const Color(0xFFEFF6FF)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (!compact) ...[
                    const SizedBox(width: 8),
                    actionButtons,
                  ],
                ],
              );

              if (compact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    content,
                    const SizedBox(height: 8),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: actionButtons,
                    ),
                  ],
                );
              }
              return content;
            },
          ),
        ),
      ),
    );
  }

  Widget _actionIconButton({
    required IconData icon,
    String? tooltip,
    VoidCallback? onPressed,
    Color? iconColor,
  }) {
    return IconButton(
      constraints: const BoxConstraints.tightFor(width: 36, height: 36),
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: 19, color: iconColor ?? RC.fg(const Color(0xFF475569))),
    );
  }

  Widget _buildSectionsTableCard() {
    final surfaces = AdminSurfaces.of(context);
    return Container(
      decoration: BoxDecoration(
        color: surfaces.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: surfaces.hairline),
        boxShadow: [
          BoxShadow(
            color: RC.bg(Colors.black).withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: _rows.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 20),
              child: Center(
                child: Text(
                  tx('هیچ بەشێکی مێنیو نییە — یەکەم چیپ زیاد بکە'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.w700, color: surfaces.textTertiary),
                ),
              ),
            )
          : Column(
              children: [
                for (var i = 0; i < _rows.length; i++)
                  _buildSectionRowCard(
                    Map<String, dynamic>.from(_rows[i] as Map),
                    i,
                  ),
              ],
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pad = AdminBreakpoints.pagePadH(context);
    final w = MediaQuery.sizeOf(context).width;
    final titleSize = w < 400 ? 17.0 : 20.0;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(0, 8, 0, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tx('ڕووکاری فرۆشگا — بەشەکانی مێنیو / چیپ'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: titleSize,
              color: AdminSurfaces.of(context).textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          BulkDeleteBar(
            lang: widget.lang,
            selectionMode: _selectionMode,
            selectedCount: _selectedIds.length,
            totalCount: _rows.length,
            busy: _bulkBusy,
            onToggleSelectionMode: _toggleSelectionMode,
            onSelectAll: _selectAllRows,
            onClearSelection: _clearSelection,
            onDeleteSelected: () => _bulkDeleteRows(deleteAll: false),
            onDeleteAll: () => _bulkDeleteRows(deleteAll: true),
            extraActions: [
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: RC.bg(const Color(0xFFEA580C)),
                  foregroundColor: RC.fg(Colors.white),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _bulkBusy ? null : () => _showDialog(),
                child: Text(
                  tx('زیادکردنی بەش / چیپ'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _buildSectionsKpiRow(),
          const SizedBox(height: 20),
          _buildFilterBar(),
          const SizedBox(height: 16),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: ErrorRetryView(message: _error!, onRetry: _load),
            )
          else
            _buildSectionsTableCard(),
        ],
      ),
    );
  }
}
