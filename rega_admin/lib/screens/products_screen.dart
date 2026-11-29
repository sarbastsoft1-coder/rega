import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../core/api/api_client.dart';
import '../core/localization/app_strings.dart';
import '../core/services/media_pick_service.dart';
import '../core/theme/admin_breakpoints.dart';
import '../core/theme/app_theme.dart';
import '../widgets/admin_top_header.dart';
import '../widgets/bulk_delete_bar.dart';
import '../widgets/common_widgets.dart';
import 'store_menu_categories_screen.dart';

import '../rega_i18n.dart';
import '../rega_colors.dart';

class ProductsScreen extends StatefulWidget {
  final ApiClient api;
  final String lang;

  const ProductsScreen({super.key, required this.api, required this.lang});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  final _searchCtrl = TextEditingController();
  int? _storeFilter;
  bool _onlyDiscounted = false;
  String _selectedAvailability = 'all'; // all | active | inactive
  bool _loading = true;
  String? _error;
  List<dynamic> _products = [];
  List<dynamic> _stores = [];
  bool _selectionMode = false;
  final Set<int> _selectedIds = {};
  bool _bulkBusy = false;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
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
        widget.api.getProducts(
          storeId: _storeFilter,
          search: _searchCtrl.text.trim(),
          hasDiscount: _onlyDiscounted ? true : null,
        ),
        widget.api.getStores(),
      ]);
      if (mounted) {
        setState(() {
          _products = results[0];
          _stores = results[1];
          _selectedIds.removeWhere(
            (id) => !_products.any((p) => (p as Map)['id'] == id),
          );
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<List<dynamic>> _loadMenuCategories(int storeId) async {
    try {
      final res = await widget.api.getStoreDetails(storeId);
      final data = res['data'] as Map<String, dynamic>? ?? res;
      return data['store_categories'] as List<dynamic>? ?? [];
    } catch (_) {
      return [];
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

  List<int> get _productIds => _products
      .map((p) => (p as Map)['id'])
      .whereType<int>()
      .toList();

  String _d(dynamic v) => AppStrings.digits(v, widget.lang);

  bool _productHasDiscount(Map<String, dynamic> p) {
    final price = (p['price'] as num?)?.toInt() ?? 0;
    final disc = (p['discount_price'] as num?)?.toInt();
    return disc != null && disc > 0 && disc < price;
  }

  List<Map<String, dynamic>> get _filteredProducts {
    return _products
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .where((p) {
          if (_selectedAvailability == 'active' && p['is_available'] != true) {
            return false;
          }
          if (_selectedAvailability == 'inactive' && p['is_available'] == true) {
            return false;
          }
          return true;
        })
        .toList();
  }

  List<int> get _filteredProductIds =>
      _filteredProducts.map((p) => p['id']).whereType<int>().toList();

  int get _kpiTotalProducts => _products.length;

  int get _kpiAvailableProducts =>
      _products.where((p) => (p as Map)['is_available'] == true).length;

  int get _kpiUnavailableProducts => _kpiTotalProducts - _kpiAvailableProducts;

  int get _kpiDiscountedProducts =>
      _products.where((p) => _productHasDiscount(Map<String, dynamic>.from(p as Map))).length;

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

  void _selectAllProducts() {
    setState(() => _selectedIds
      ..clear()
      ..addAll(_filteredProductIds));
  }

  void _toggleProductSelected(int id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  Future<void> _bulkDeleteProducts({required bool deleteAll}) async {
    final ids = deleteAll ? _productIds : _selectedIds.toList();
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
      deleteOne: widget.api.deleteProduct,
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

  Future<void> _confirmDelete(Map<String, dynamic> product) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        insetPadding: AdminBreakpoints.dialogInset(ctx),
        contentPadding: AdminBreakpoints.dialogContentPadding(ctx),
        actionsOverflowButtonSpacing: 8,
        title: Text(
          AppStrings.tr('delete', widget.lang),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        content: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: AdminBreakpoints.dialogWidth(ctx, max: 420),
            maxHeight: AdminBreakpoints.dialogContentMaxHeight(ctx, max: 260),
          ),
          child: SingleChildScrollView(
            child: Text(AppStrings.tr('confirm_delete_item', widget.lang)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppStrings.tr('cancel', widget.lang)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: RegaColors.crimson,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(AppStrings.tr('delete', widget.lang)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.deleteProduct(product['id'] as int);
      _showSnack(AppStrings.tr('vendor_item_deleted', widget.lang));
      _load();
    } catch (e) {
      _showSnack(e.toString(), error: true);
    }
  }

  Future<({String name, Uint8List bytes})?> _pickAndCompressProductImage() {
    return MediaPickService.pickImageForUpload();
  }

  Widget _productImagePlaceholder() {
    return Container(
      color: RC.bg(Color(0xFFF1F5F9)),
      padding: const EdgeInsets.all(12),
      alignment: Alignment.center,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.image_outlined, size: 36, color: RC.fg(Colors.black38)),
          const SizedBox(height: 6),
          Text(
            AppStrings.tr('item_image_placeholder', widget.lang),
            textAlign: TextAlign.center,
            style: TextStyle(color: RC.fg(Colors.black45), fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  void _showProductDialog({Map<String, dynamic>? existing}) {
    final isEdit = existing != null;
    final nameKuCtrl = TextEditingController(text: existing?['name_ku']?.toString() ?? '');
    final nameEnCtrl = TextEditingController(text: existing?['name_en']?.toString() ?? '');
    final descKuCtrl = TextEditingController(text: existing?['description_ku']?.toString() ?? '');
    final descArCtrl = TextEditingController(text: existing?['description_ar']?.toString() ?? '');
    final priceCtrl = TextEditingController(text: (existing?['price'] ?? '').toString());
    final costCtrl = TextEditingController(text: (existing?['cost_price'] ?? '').toString());
    final discountCtrl = TextEditingController(text: existing?['discount_price']?.toString() ?? '');
    final imgCtrl = TextEditingController(text: existing?['image_url']?.toString() ?? '');

    int? storeId = existing?['store_id'] as int? ??
        _storeFilter ??
        (_stores.isNotEmpty ? (_stores.first as Map<String, dynamic>)['id'] as int : null);
    int? categoryId = existing?['store_category_id'] as int?;
    bool isAvailable = existing?['is_available'] != false;
    List<dynamic> menuCategories = [];
    var catsLoading = false;
    var catsFetchStarted = false;
    ({String name, Uint8List bytes})? pendingImage;
    var pickingImage = false;
    var uploadingImage = false;
    String? imageUploadError;
    var imageUploadOk = false;
    var saving = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          Future<void> loadCats(int? id) async {
            if (id == null) {
              setDialogState(() {
                menuCategories = [];
                categoryId = null;
                catsLoading = false;
              });
              return;
            }
            setDialogState(() => catsLoading = true);
            final cats = await _loadMenuCategories(id);
            if (!ctx.mounted) return;
            setDialogState(() {
              menuCategories = cats;
              final stillValid = cats.any((c) => (c as Map)['id'] == categoryId);
              if (!stillValid) categoryId = null;
              catsLoading = false;
            });
          }

          Future<void> pickCompressAndUpload() async {
            if (saving || pickingImage || uploadingImage) return;
            setDialogState(() {
              pickingImage = true;
              imageUploadError = null;
              imageUploadOk = false;
            });
            try {
              final picked = await _pickAndCompressProductImage();
              if (picked == null || !ctx.mounted) return;
              setDialogState(() {
                pendingImage = picked;
                pickingImage = false;
                uploadingImage = true;
              });
              final up = await widget.api.uploadMedia(picked.bytes, picked.name);
              final url = up['url']?.toString();
              if (url == null || url.isEmpty) {
                throw Exception(AppStrings.tr('item_image_upload_failed', widget.lang));
              }
              if (!ctx.mounted) return;
              imgCtrl.text = url;
              setDialogState(() {
                uploadingImage = false;
                imageUploadOk = true;
                imageUploadError = null;
              });
            } catch (e) {
              if (!ctx.mounted) return;
              final friendly = AppStrings.tr('item_image_upload_failed', widget.lang);
              setDialogState(() {
                pickingImage = false;
                uploadingImage = false;
                imageUploadOk = false;
                imageUploadError = friendly;
              });
              _showSnack(
                friendly,
                error: true,
              );
            }
          }

          if (!catsFetchStarted && storeId != null) {
            catsFetchStarted = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (ctx.mounted) loadCats(storeId);
            });
          }

          final previewUrl = imgCtrl.text.trim();
          final resolvedPreview =
              previewUrl.isEmpty ? '' : widget.api.resolveMediaUrl(previewUrl);
          final busyImage = pickingImage || uploadingImage;
          final hasPreview = pendingImage != null || resolvedPreview.isNotEmpty;

          return AlertDialog(
            insetPadding: AdminBreakpoints.dialogInset(ctx),
            contentPadding: AdminBreakpoints.dialogContentPadding(ctx),
            actionsOverflowButtonSpacing: 8,
            title: Text(
              tx(isEdit
                  ? AppStrings.tr('edit_vendor_item', widget.lang)
                  : AppStrings.tr('add_vendor_item', widget.lang)),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            content: SizedBox(
              width: AdminBreakpoints.dialogWidth(ctx, max: 500),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: AdminBreakpoints.dialogContentMaxHeight(ctx, max: 580),
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DropdownButtonFormField<int>(
                        isExpanded: true,
                        initialValue: storeId,
                        decoration: InputDecoration(
                          labelText: AppStrings.tr('vendor_store_required', widget.lang),
                        ),
                        items: _stores.map((s) {
                          final m = s as Map<String, dynamic>;
                          return DropdownMenuItem<int>(
                            value: m['id'] as int,
                            child: Text(
                              tx(m['name_ku']?.toString() ?? ''),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                        onChanged: saving
                            ? null
                            : (v) {
                                setDialogState(() {
                                  storeId = v;
                                  categoryId = null;
                                });
                                loadCats(v);
                              },
                      ),
                      const SizedBox(height: 12),
                      if (catsLoading)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: LinearProgressIndicator(),
                        )
                      else if (menuCategories.isNotEmpty)
                        DropdownButtonFormField<int?>(
                          isExpanded: true,
                          key: ValueKey('menu-cat-$storeId-${menuCategories.length}'),
                          initialValue: categoryId,
                          decoration: InputDecoration(
                            labelText: AppStrings.tr('menu_category', widget.lang),
                          ),
                          items: [
                            DropdownMenuItem<int?>(
                              value: null,
                              child: Text(
                                AppStrings.tr('no_menu_category', widget.lang),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            ...menuCategories.map((c) {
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
                          onChanged: saving ? null : (v) => setDialogState(() => categoryId = v),
                        ),
                      if (menuCategories.isNotEmpty) const SizedBox(height: 12),
                      TextField(
                        controller: nameKuCtrl,
                        enabled: !saving,
                        decoration: InputDecoration(
                          labelText: AppStrings.tr('item_name_ku', widget.lang),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: nameEnCtrl,
                        enabled: !saving,
                        decoration: InputDecoration(
                          labelText: AppStrings.tr('name_en_field', widget.lang),
                        ),
                      ),
                      const SizedBox(height: 12),
                      ResponsiveFormRow(
                        breakpoint: 380,
                        first: TextField(
                          controller: costCtrl,
                          enabled: !saving,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: tx('نرخی کڕین / Cost (IQD) *'),
                          ),
                        ),
                        second: TextField(
                          controller: priceCtrl,
                          enabled: !saving,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: AppStrings.tr('item_price', widget.lang),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: discountCtrl,
                        enabled: !saving,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: AppStrings.tr('item_discount_price', widget.lang),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: descKuCtrl,
                        enabled: !saving,
                        maxLines: 2,
                        decoration: InputDecoration(
                          labelText: AppStrings.tr('item_desc_ku', widget.lang),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: descArCtrl,
                        enabled: !saving,
                        maxLines: 2,
                        decoration: InputDecoration(
                          labelText: AppStrings.tr('item_desc_ar', widget.lang),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        AppStrings.tr('item_image_placeholder', widget.lang),
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                      ),
                      const SizedBox(height: 8),
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: (saving || busyImage) ? null : pickCompressAndUpload,
                          borderRadius: BorderRadius.circular(14),
                          child: Ink(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: imageUploadError != null
                                    ? RegaColors.crimson
                                    : (imageUploadOk || hasPreview)
                                        ? RegaColors.orange
                                        : RC.bg(Color(0xFFE2E8F0)),
                                width: 1.5,
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(13),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxHeight: 200),
                                child: AspectRatio(
                                  aspectRatio: 1.35,
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      if (pendingImage != null)
                                        Image.memory(
                                          pendingImage!.bytes,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) => _productImagePlaceholder(),
                                        )
                                      else if (resolvedPreview.isNotEmpty)
                                        Image.network(
                                          resolvedPreview,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) => _productImagePlaceholder(),
                                        )
                                      else
                                        _productImagePlaceholder(),
                                      if (!hasPreview)
                                        Container(
                                          color: RC.bg(Color(0xAA0F172A)),
                                          padding: const EdgeInsets.all(12),
                                          alignment: Alignment.center,
                                          child: Column(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            children: [
                                              Icon(
                                                Icons.add_photo_alternate_rounded,
                                                color: RC.fg(Colors.white),
                                                size: 40,
                                              ),
                                              const SizedBox(height: 8),
                                              Text(
                                                AppStrings.tr('item_image_tap_hint', widget.lang),
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                  color: RC.fg(Colors.white),
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 13,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      if (busyImage)
                                        Container(
                                          color: RC.bg(Color(0x880F172A)),
                                          padding: const EdgeInsets.all(12),
                                          alignment: Alignment.center,
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              CircularProgressIndicator(color: Colors.white),
                                              const SizedBox(height: 10),
                                              Text(
                                                tx(pickingImage
                                                    ? AppStrings.tr('item_image_compressing', widget.lang)
                                                    : AppStrings.tr('item_image_uploading', widget.lang)),
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                  color: RC.fg(Colors.white),
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: (saving || busyImage) ? null : pickCompressAndUpload,
                          style: FilledButton.styleFrom(
                            backgroundColor: RegaColors.orange,
                            foregroundColor: RC.fg(Colors.white),
                            minimumSize: const Size(double.infinity, 44),
                          ),
                          icon: busyImage
                              ? SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: RC.bg(Colors.white),
                                  ),
                                )
                              : Icon(
                                  hasPreview
                                      ? Icons.sync_rounded
                                      : Icons.cloud_upload_rounded,
                                  size: 18,
                                ),
                          label: Text(
                            tx(busyImage
                                ? (pickingImage
                                    ? AppStrings.tr('item_image_compressing', widget.lang)
                                    : AppStrings.tr('item_image_uploading', widget.lang))
                                : (hasPreview
                                    ? AppStrings.tr('item_image_change', widget.lang)
                                    : AppStrings.tr('item_image_pick', widget.lang))),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      if (imageUploadOk) ...[
                        const SizedBox(height: 8),
                        Text(
                          AppStrings.tr('item_image_upload_ok', widget.lang),
                          style: const TextStyle(
                            color: RegaColors.emeraldDark,
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                      if (imageUploadError != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          tx(imageUploadError!),
                          style: const TextStyle(
                            color: RegaColors.crimson,
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                      const SizedBox(height: 4),
                      Theme(
                        data: Theme.of(ctx).copyWith(dividerColor: Colors.transparent),
                        child: ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          childrenPadding: EdgeInsets.zero,
                          title: Text(
                            AppStrings.tr('item_image_or_url', widget.lang),
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                          ),
                          children: [
                            TextField(
                              controller: imgCtrl,
                              enabled: !saving && !busyImage,
                              onChanged: (_) => setDialogState(() {
                                imageUploadOk = false;
                              }),
                              decoration: InputDecoration(
                                hintText: tx('https://...'),
                                isDense: true,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          tx(isAvailable
                              ? AppStrings.tr('item_available', widget.lang)
                              : AppStrings.tr('item_unavailable', widget.lang)),
                        ),
                        value: isAvailable,
                        onChanged: saving ? null : (v) => setDialogState(() => isAvailable = v),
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
                        final price = int.tryParse(priceCtrl.text.trim());
                        final cost = int.tryParse(costCtrl.text.trim());
                        if (storeId == null || nameKuCtrl.text.trim().isEmpty || price == null || cost == null) {
                          _showSnack(AppStrings.tr('vendor_item_validation', widget.lang), error: true);
                          return;
                        }
                        if (cost < 0 || cost >= price) {
                          _showSnack('نرخی فرۆشتن دەبێت لە نرخی کڕین زیاتر بێت', error: true);
                          return;
                        }
                        setDialogState(() => saving = true);
                        try {
                          String? imageUrl =
                              imgCtrl.text.trim().isEmpty ? null : imgCtrl.text.trim();
                          // Fallback: if a local image was picked but not yet uploaded
                          if (pendingImage != null && (imageUrl == null || imageUrl.isEmpty)) {
                            final up = await widget.api.uploadMedia(
                              pendingImage!.bytes,
                              pendingImage!.name,
                            );
                            imageUrl = up['url']?.toString();
                            if (imageUrl == null || imageUrl.isEmpty) {
                              throw Exception(
                                AppStrings.tr('item_image_upload_failed', widget.lang),
                              );
                            }
                            imgCtrl.text = imageUrl;
                          }
                          final disc = int.tryParse(discountCtrl.text.trim());
                          final payload = <String, dynamic>{
                            'store_id': storeId,
                            'store_category_id': categoryId,
                            'name_ku': nameKuCtrl.text.trim(),
                            'name_en': nameEnCtrl.text.trim().isEmpty ? null : nameEnCtrl.text.trim(),
                            'description_ku':
                                descKuCtrl.text.trim().isEmpty ? null : descKuCtrl.text.trim(),
                            'description_ar':
                                descArCtrl.text.trim().isEmpty ? null : descArCtrl.text.trim(),
                            'price': price,
                            'cost_price': cost,
                            'discount_price': disc,
                            'is_available': isAvailable,
                            if (imageUrl != null && imageUrl.isNotEmpty) 'image_url': imageUrl,
                          };
                          if (isEdit) {
                            await widget.api.updateProduct(existing['id'] as int, payload);
                            _showSnack(AppStrings.tr('vendor_item_saved', widget.lang));
                          } else {
                            await widget.api.createProduct(payload);
                            _showSnack(AppStrings.tr('vendor_item_created', widget.lang));
                          }
                          if (ctx.mounted) Navigator.pop(ctx);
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

  Widget _buildProductsTopHeader() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final isCompact = w < AdminBreakpoints.headerCompact;
        final isNarrow = w < 960;
        final titleSize = w < 400 ? 18.0 : 22.0;

        final titleBlock = Text(
          AppStrings.tr('nav_vendor_items', widget.lang),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: titleSize,
            fontWeight: FontWeight.w900,
            color: AdminSurfaces.of(context).textPrimary,
          ),
        );

        final topActions = AdminTopBarRow(
          searchCtrl: _searchCtrl,
          hintText: AppStrings.tr('search_vendor_items', widget.lang),
          onSearchChanged: (_) => _load(),
        );

        if (isCompact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              topActions,
              const SizedBox(height: 12),
              titleBlock,
            ],
          );
        }
        if (isNarrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              titleBlock,
              const SizedBox(height: 12),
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

  Widget _buildProductsKpiRow() {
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
              title: AppStrings.tr('nav_vendor_items', widget.lang),
              value: _d(_kpiTotalProducts),
              icon: Icons.fastfood_rounded,
              iconBg: RC.bg(const Color(0xFFFFEDD5)),
              iconColor: RC.fg(const Color(0xFFEA580C)),
            ),
            cell(
              title: AppStrings.tr('item_available', widget.lang),
              value: _d(_kpiAvailableProducts),
              icon: Icons.check_circle_outline_rounded,
              iconBg: RC.bg(const Color(0xFFDCFCE7)),
              iconColor: RC.fg(const Color(0xFF16A34A)),
            ),
            cell(
              title: AppStrings.tr('item_unavailable', widget.lang),
              value: _d(_kpiUnavailableProducts),
              icon: Icons.pause_circle_outline_rounded,
              iconBg: RC.bg(const Color(0xFFFEE2E2)),
              iconColor: RC.fg(const Color(0xFFDC2626)),
            ),
            cell(
              title: AppStrings.tr('only_discounted', widget.lang),
              value: _d(_kpiDiscountedProducts),
              icon: Icons.local_offer_outlined,
              iconBg: RC.bg(const Color(0xFFFFEDD5)),
              iconColor: RC.fg(const Color(0xFFEA580C)),
            ),
          ],
        );
      },
    );
  }

  Widget _buildProductsFilterBar() {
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

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                filterField(
                  label: AppStrings.tr('status', widget.lang),
                  child: _buildAvailabilityStatusPills(),
                ),
                filterField(
                  label: AppStrings.tr('filter_by_vendor', widget.lang),
                  child: _buildStoreDropdownPill(),
                ),
                filterField(
                  label: AppStrings.tr('only_discounted', widget.lang),
                  child: _buildDiscountedToggleChip(),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildAvailabilityStatusPills() {
    final surfaces = AdminSurfaces.of(context);
    const options = ['all', 'active', 'inactive'];
    final labels = [
      AppStrings.tr('all_statuses', widget.lang),
      AppStrings.tr('item_available', widget.lang),
      AppStrings.tr('item_unavailable', widget.lang),
    ];

    return Container(
      constraints: const BoxConstraints(minHeight: 40),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: surfaces.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: RC.bg(const Color(0xFFE2E8F0))),
      ),
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          for (var i = 0; i < options.length; i++)
            _buildFilterPill(
              selected: _selectedAvailability == options[i],
              label: labels[i],
              onTap: () => setState(() => _selectedAvailability = options[i]),
            ),
        ],
      ),
    );
  }

  Widget _buildFilterPill({
    required bool selected,
    required String label,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? RC.bg(const Color(0xFFFFEDD5)) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: selected
                ? Border.all(color: RC.bg(const Color(0xFFEA580C)).withValues(alpha: 0.35))
                : null,
          ),
          child: Text(
            tx(label),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: selected
                  ? RC.fg(const Color(0xFFEA580C))
                  : AdminSurfaces.of(context).textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStoreDropdownPill() {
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
          value: _storeFilter,
          isExpanded: true,
          isDense: true,
          icon: Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: RC.fg(const Color(0xFF64748B))),
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: surfaces.textPrimary,
          ),
          items: [
            DropdownMenuItem<int?>(
              value: null,
              child: Text(
                tx(AppStrings.tr('all_vendors', widget.lang)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            ..._stores.map((s) {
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
    );
  }

  Widget _buildDiscountedToggleChip() {
    final surfaces = AdminSurfaces.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          setState(() => _onlyDiscounted = !_onlyDiscounted);
          _load();
        },
        borderRadius: BorderRadius.circular(10),
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: _onlyDiscounted
                ? RC.bg(const Color(0xFFFEE2E2))
                : surfaces.card,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: _onlyDiscounted
                  ? RC.bg(const Color(0xFFDC2626)).withValues(alpha: 0.35)
                  : RC.bg(const Color(0xFFE2E8F0)),
            ),
          ),
          child: Text(
            tx(AppStrings.tr('only_discounted', widget.lang)),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: _onlyDiscounted
                  ? RC.fg(const Color(0xFFDC2626))
                  : surfaces.textPrimary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProductThumb(String? imageUrlRaw, {double size = 52}) {
    final imageUrl = widget.api.resolveMediaUrl(imageUrlRaw ?? '');
    const radius = 11.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: size,
        height: size,
        child: imageUrl.isNotEmpty
            ? Image.network(
                imageUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _productThumbPlaceholder(size),
              )
            : _productThumbPlaceholder(size),
      ),
    );
  }

  Widget _productThumbPlaceholder(double size) {
    return Container(
      width: size,
      height: size,
      color: AdminSurfaces.of(context).chipFill,
      alignment: Alignment.center,
      child: Icon(Icons.fastfood_rounded, size: size * 0.42, color: RC.fg(const Color(0xFF94A3B8))),
    );
  }

  Widget _buildAvailabilityChip(bool avail) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: avail ? RC.bg(const Color(0xFFDCFCE7)) : RC.bg(const Color(0xFFFEE2E2)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        tx(avail
            ? AppStrings.tr('item_available', widget.lang)
            : AppStrings.tr('item_unavailable', widget.lang)),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          color: avail ? RC.fg(const Color(0xFF16A34A)) : RC.fg(const Color(0xFFDC2626)),
        ),
      ),
    );
  }

  Widget _buildProductRowActions(Map<String, dynamic> p, {bool compact = false}) {
    final avail = p['is_available'] == true;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Switch(
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          value: avail,
          onChanged: (_) async {
            try {
              await widget.api.toggleProductAvailability(p['id'] as int);
              _load();
            } catch (e) {
              _showSnack(e.toString(), error: true);
            }
          },
        ),
        if (!compact) const SizedBox(width: 4),
        InkWell(
          onTap: () => _showProductDialog(existing: p),
          borderRadius: BorderRadius.circular(8),
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: AdminSurfaces.of(context).chipFill,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(Icons.edit_outlined, size: 17, color: RC.fg(const Color(0xFF475569))),
          ),
        ),
        const SizedBox(width: 6),
        InkWell(
          onTap: () => _confirmDelete(p),
          borderRadius: BorderRadius.circular(8),
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: AdminSurfaces.of(context).chipFill,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(Icons.delete_outline, size: 17, color: RC.fg(const Color(0xFFDC2626))),
          ),
        ),
      ],
    );
  }

  Widget _buildProductMobileCard(Map<String, dynamic> p) {
    final surfaces = AdminSurfaces.of(context);
    final productId = p['id'] as int?;
    final selected = productId != null && _selectedIds.contains(productId);
    final store = p['store'] as Map<String, dynamic>?;
    final menuCat = p['store_category'] as Map<String, dynamic>?;
    final price = (p['price'] as num?)?.toInt() ?? 0;
    final disc = (p['discount_price'] as num?)?.toInt();
    final hasDiscount = _productHasDiscount(p);
    final avail = p['is_available'] == true;

    return Material(
      color: selected ? RC.bg(const Color(0xFFEA580C)).withValues(alpha: 0.08) : Colors.transparent,
      child: InkWell(
        onTap: _selectionMode && productId != null
            ? () => _toggleProductSelected(productId)
            : null,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: surfaces.hairline)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_selectionMode && productId != null)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: BulkSelectBadge(
                        selected: selected,
                        onChanged: (_) => _toggleProductSelected(productId),
                      ),
                    ),
                  _buildProductThumb(p['image_url']?.toString()),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tx(p['name_ku']?.toString() ?? ''),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tx([
                            store?['name_ku']?.toString() ?? '',
                            if (menuCat?['name_ku'] != null) menuCat!['name_ku'].toString(),
                          ].where((s) => s.isNotEmpty).join(' • ')),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: surfaces.textTertiary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  _buildAvailabilityChip(avail),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          tx(formatIqd(hasDiscount ? disc! : price, lang: widget.lang)),
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            color: RegaColors.emeraldDark,
                            fontSize: 13,
                          ),
                        ),
                        if (hasDiscount)
                          Text(
                            tx(formatIqd(price, lang: widget.lang)),
                            style: const TextStyle(
                              decoration: TextDecoration.lineThrough,
                              color: RegaColors.crimson,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                  ),
                  _buildProductRowActions(p, compact: true),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProductsTableCard(List<Map<String, dynamic>> list) {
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
      child: LayoutBuilder(
        builder: (context, constraints) {
          final useCards = constraints.maxWidth < 720;
          if (list.isEmpty) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 20),
              child: Center(
                child: Text(
                  tx(AppStrings.tr('no_results', widget.lang)),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: surfaces.textTertiary,
                  ),
                ),
              ),
            );
          }
          if (useCards) {
            return Column(children: list.map(_buildProductMobileCard).toList());
          }

          final lang = widget.lang;
          Widget headerCell(String text, {int flex = 1}) {
            return Expanded(
              flex: flex,
              child: Text(
                tx(text),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: surfaces.textSecondary,
                ),
              ),
            );
          }

          return Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: surfaces.mutedFill,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                ),
                child: Row(
                  children: [
                    if (_selectionMode) const SizedBox(width: 36),
                    const SizedBox(width: 52 + 10),
                    headerCell(AppStrings.tr('item_name_ku', lang), flex: 3),
                    headerCell(AppStrings.tr('filter_by_vendor', lang), flex: 2),
                    headerCell(AppStrings.tr('menu_category', lang), flex: 2),
                    headerCell(AppStrings.tr('item_price', lang), flex: 2),
                    headerCell(AppStrings.tr('status', lang), flex: 2),
                    Expanded(flex: 3, child: const SizedBox()),
                  ],
                ),
              ),
              ...list.map((p) {
                final productId = p['id'] as int?;
                final selected = productId != null && _selectedIds.contains(productId);
                final store = p['store'] as Map<String, dynamic>?;
                final menuCat = p['store_category'] as Map<String, dynamic>?;
                final price = (p['price'] as num?)?.toInt() ?? 0;
                final disc = (p['discount_price'] as num?)?.toInt();
                final hasDiscount = _productHasDiscount(p);
                final avail = p['is_available'] == true;

                return Material(
                  color: selected
                      ? RC.bg(const Color(0xFFEA580C)).withValues(alpha: 0.06)
                      : Colors.transparent,
                  child: InkWell(
                    onTap: _selectionMode && productId != null
                        ? () => _toggleProductSelected(productId)
                        : null,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        border: Border(bottom: BorderSide(color: surfaces.hairline)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          if (_selectionMode && productId != null)
                            Padding(
                              padding: const EdgeInsetsDirectional.only(end: 8),
                              child: BulkSelectBadge(
                                selected: selected,
                                onChanged: (_) => _toggleProductSelected(productId),
                              ),
                            ),
                          _buildProductThumb(p['image_url']?.toString()),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 3,
                            child: Text(
                              tx(p['name_ku']?.toString() ?? ''),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              tx(store?['name_ku']?.toString() ?? '—'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, color: surfaces.textSecondary),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              tx(menuCat?['name_ku']?.toString() ?? '—'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, color: surfaces.textSecondary),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tx(formatIqd(hasDiscount ? disc! : price, lang: widget.lang)),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 12,
                                    color: RegaColors.emeraldDark,
                                  ),
                                ),
                                if (hasDiscount)
                                  Text(
                                    tx(formatIqd(price, lang: widget.lang)),
                                    style: const TextStyle(
                                      decoration: TextDecoration.lineThrough,
                                      color: RegaColors.crimson,
                                      fontSize: 10.5,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: _buildAvailabilityChip(avail),
                            ),
                          ),
                          Expanded(
                            flex: 3,
                            child: Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: _buildProductRowActions(p),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ],
          );
        },
      ),
    );
  }

  Widget _buildItemsTab() {
    final padH = AdminBreakpoints.pagePadH(context);
    final filtered = _filteredProducts;

    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(horizontal: padH, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildProductsTopHeader(),
          const SizedBox(height: 12),
          BulkDeleteBar(
            lang: widget.lang,
            selectionMode: _selectionMode,
            selectedCount: _selectedIds.length,
            totalCount: filtered.length,
            busy: _bulkBusy,
            onToggleSelectionMode: _toggleSelectionMode,
            onSelectAll: _selectAllProducts,
            onClearSelection: _clearSelection,
            onDeleteSelected: () => _bulkDeleteProducts(deleteAll: false),
            onDeleteAll: () => _bulkDeleteProducts(deleteAll: true),
            extraActions: [
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: RC.bg(const Color(0xFFEA580C)),
                  foregroundColor: RC.fg(Colors.white),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _bulkBusy ? null : () => _showProductDialog(),
                child: Text(
                  tx(AppStrings.tr('add_vendor_item', widget.lang)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _buildProductsKpiRow(),
          const SizedBox(height: 20),
          _buildProductsFilterBar(),
          const SizedBox(height: 16),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            ErrorRetryView(message: _error!, onRetry: _load)
          else
            _buildProductsTableCard(filtered),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(AdminBreakpoints.pagePadH(context), 12, AdminBreakpoints.pagePadH(context), 0),
          child: TabBar(
            controller: _tabCtrl,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: RC.fg(const Color(0xFFEA580C)),
            unselectedLabelColor: RC.fg(const Color(0xFF64748B)),
            indicatorColor: RC.bg(const Color(0xFFEA580C)),
            labelStyle: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13),
            tabs: [
              Tab(text: tx('بەرهەمەکان (Vendor Items)')),
              Tab(text: tx('ڕووکاری فرۆشگا / چیپەکان')),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabCtrl,
            children: [
              _buildItemsTab(),
              StoreMenuCategoriesScreen(api: widget.api, lang: widget.lang),
            ],
          ),
        ),
      ],
    );
  }
}
