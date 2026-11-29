import 'package:flutter/material.dart';

import '../core/api/api_client.dart';
import '../core/iraq_phone_formatter.dart';
import '../core/services/open_url_io.dart'
    if (dart.library.html) '../core/services/open_url_web.dart';
import '../core/theme/admin_breakpoints.dart';
import '../core/theme/app_theme.dart';
import '../rega_colors.dart';
import '../rega_i18n.dart';
import '../widgets/common_widgets.dart';

/// Admin inbox for customer داواکاری ڕاستەوخۆ (SupportTicket category=direct_request).
class DirectRequestsScreen extends StatefulWidget {
  const DirectRequestsScreen({
    super.key,
    required this.api,
    required this.lang,
    this.onChanged,
  });

  final ApiClient api;
  final String lang;
  final VoidCallback? onChanged;

  @override
  State<DirectRequestsScreen> createState() => _DirectRequestsScreenState();
}

class _DirectRequestsScreenState extends State<DirectRequestsScreen> {
  bool _loading = true;
  String? _error;
  String _statusFilter = 'open';
  List<Map<String, dynamic>> _tickets = [];
  final Set<int> _busyIds = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final raw = await widget.api.getTickets(
        status: _statusFilter,
        category: 'direct_request',
      );
      if (!mounted) return;
      setState(() {
        _tickets = raw
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      });
    } catch (e) {
      if (mounted && !silent) setState(() => _error = e.toString());
    } finally {
      if (mounted && !silent) setState(() => _loading = false);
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

  Map<String, dynamic> _parsed(Map<String, dynamic> t) {
    final nested = t['direct_request'];
    if (nested is Map) return Map<String, dynamic>.from(nested);
    return {
      'address': t['address'],
      'phone': t['request_phone'] ?? t['phone'],
      'notes': t['notes'],
      'image_url': t['image_url'],
    };
  }

  String? _imageUrlOf(Map<String, dynamic> t) {
    final p = _parsed(t);
    final raw = (p['image_url'] ?? t['image_url'])?.toString();
    final resolved = widget.api.resolveMediaUrl(raw);
    return resolved.isEmpty ? null : resolved;
  }

  void _openImage(String? url) {
    final resolved = widget.api.resolveMediaUrl(url);
    if (resolved.isEmpty) {
      _showSnack('هیچ وێنەیەک نییە', error: true);
      return;
    }

    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: AdminBreakpoints.dialogInset(ctx),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: AdminBreakpoints.dialogWidth(ctx, max: 720),
            maxHeight: AdminBreakpoints.dialogMaxHeight(ctx, fraction: 0.90),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        tx('وێنەی داواکاری'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                      ),
                    ),
                    IconButton(
                      tooltip: tx('کردنەوە لە تابێکی نوێ'),
                      onPressed: () {
                        try {
                          openExternalUrl(resolved);
                        } catch (_) {
                          _showSnack('نەتوانرا فایل بکرێتەوە', error: true);
                        }
                      },
                      icon: const Icon(Icons.open_in_new_rounded),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: InteractiveViewer(
                      child: Image.network(
                        resolved,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(tx('نەتوانرا وێنە باربکرێت')),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _accept(Map<String, dynamic> ticket) async {
    final id = (ticket['id'] as num?)?.toInt();
    if (id == null || _busyIds.contains(id)) return;
    setState(() => _busyIds.add(id));
    try {
      await widget.api.updateTicket(id, {
        'status': 'in_progress',
        'admin_reply': 'داواکاری قبوڵکرا',
      });
      _showSnack('داواکاری قبوڵکرا');
      widget.onChanged?.call();
      await _load(silent: true);
    } catch (e) {
      _showSnack(e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busyIds.remove(id));
    }
  }

  Future<void> _resolve(Map<String, dynamic> ticket) async {
    final id = (ticket['id'] as num?)?.toInt();
    if (id == null || _busyIds.contains(id)) return;
    setState(() => _busyIds.add(id));
    try {
      await widget.api.updateTicket(id, {
        'status': 'resolved',
        'admin_reply': ticket['admin_reply']?.toString().isNotEmpty == true
            ? ticket['admin_reply']
            : 'داواکاری تەواوکرا',
      });
      _showSnack('داواکاری تەواوکرا');
      widget.onChanged?.call();
      await _load(silent: true);
    } catch (e) {
      _showSnack(e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busyIds.remove(id));
    }
  }

  void _showDetails(Map<String, dynamic> ticket) {
    final parsed = _parsed(ticket);
    final user = ticket['user'] is Map
        ? Map<String, dynamic>.from(ticket['user'] as Map)
        : <String, dynamic>{};
    final imageUrl = _imageUrlOf(ticket);
    final phone = (parsed['phone'] ?? user['phone'] ?? '').toString();
    final status = ticket['status']?.toString() ?? 'open';

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        insetPadding: AdminBreakpoints.dialogInset(ctx),
        contentPadding: AdminBreakpoints.dialogContentPadding(ctx),
        actionsOverflowButtonSpacing: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            Expanded(
              child: Text(
                tx(ticket['subject']?.toString() ?? 'داواکاری ڕاستەوخۆ'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
              ),
            ),
            const SizedBox(width: 8),
            StatusBadge(status: status, lang: widget.lang),
          ],
        ),
        content: SizedBox(
          width: AdminBreakpoints.dialogWidth(ctx, max: 520),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: AdminBreakpoints.dialogContentMaxHeight(ctx, max: 540),
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    tx('${ticket['ticket_number'] ?? ''}  •  ${ticket['created_at'] ?? ''}'),
                    style: TextStyle(
                      fontSize: 12,
                      color: RC.fg(Colors.grey.shade600),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _detailRow(tx('کڕیار'), '${user['name'] ?? '-'}'),
                  _detailRow(
                    tx('ژمارەی مۆبایل'),
                    IraqPhoneFormatter.display(phone.isEmpty ? '-' : phone),
                    ltrValue: phone.isNotEmpty,
                  ),
                  _detailRow(tx('ناونیشانی داواکاری'), (parsed['address'] ?? '-').toString()),
                  _detailRow(tx('تێبینی بابەت'), (parsed['notes'] ?? '-').toString()),
                  if (imageUrl != null) ...[
                    const SizedBox(height: 12),
                    Text(tx('وێنەی بابەت'), style: const TextStyle(fontWeight: FontWeight.w900)),
                    const SizedBox(height: 8),
                    InkWell(
                      onTap: () => _openImage(imageUrl),
                      borderRadius: BorderRadius.circular(12),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: AspectRatio(
                          aspectRatio: 16 / 9,
                          child: Image.network(
                            imageUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => ColoredBox(
                              color: AdminSurfaces.of(ctx).chipFill,
                              child: Center(child: Text(tx('نەتوانرا وێنە باربکرێت'))),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextButton(
                      onPressed: () => _openImage(imageUrl),
                      child: Text(tx('کردنەوەی وێنە'), style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tx('داخستن'), style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
          if (status == 'open')
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: RegaColors.orange,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () async {
                Navigator.pop(ctx);
                await _accept(ticket);
              },
              child: Text(tx('قبوڵکردن'), style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
          if (status == 'in_progress')
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: RegaColors.emeraldDark,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () async {
                Navigator.pop(ctx);
                await _resolve(ticket);
              },
              child: Text(tx('تەواوکردن'), style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value, {bool ltrValue = false}) {
    final surfaces = AdminSurfaces.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: ResponsiveDetailRow(
        label: label,
        value: value,
        ltrValue: ltrValue,
        labelStyle: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: surfaces.textTertiary),
        valueStyle: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: surfaces.textPrimary),
      ),
    );
  }

  Widget _statusFilterChip(String value, String label) {
    final surfaces = AdminSurfaces.of(context);
    final selected = _statusFilter == value;
    return InkWell(
      onTap: () {
        if (_statusFilter == value) return;
        setState(() => _statusFilter = value);
        _load();
      },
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

  @override
  Widget build(BuildContext context) {
    final padH = AdminBreakpoints.pagePadH(context);
    const filters = [
      ('open', 'کراوە'),
      ('in_progress', 'لە کاردایە'),
      ('resolved', 'چارەسەرکرا'),
      ('all', 'هەموو'),
    ];
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(padH, 8, padH, 0),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final chips = [
                    for (final f in filters)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: _statusFilterChip(f.$1, f.$2),
                      ),
                  ];
                  return Row(
                    children: [
                      Expanded(
                        child: constraints.maxWidth < AdminBreakpoints.phone
                            ? SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(children: chips),
                              )
                            : Wrap(spacing: 0, runSpacing: 8, children: chips),
                      ),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          side: BorderSide(color: AdminSurfaces.of(context).hairline),
                        ),
                        onPressed: () => _load(),
                        child: Text(tx('نوێکردنەوە'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? ErrorRetryView(message: _error!, onRetry: _load)
                  : _tickets.isEmpty
                      ? Center(
                          child: Text(
                            tx('هیچ داواکاری ڕاستەوخۆیەک نییە'),
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: RC.fg(Colors.grey.shade600),
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: EdgeInsets.fromLTRB(padH, 4, padH, 24),
                          itemCount: _tickets.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (_, i) => Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1120),
                              child: _buildCard(_tickets[i]),
                            ),
                          ),
                        ),
        ),
      ],
    );
  }

  Widget _buildCard(Map<String, dynamic> ticket) {
    final surfaces = AdminSurfaces.of(context);
    final parsed = _parsed(ticket);
    final user = ticket['user'] is Map
        ? Map<String, dynamic>.from(ticket['user'] as Map)
        : <String, dynamic>{};
    final status = ticket['status']?.toString() ?? 'open';
    final id = (ticket['id'] as num?)?.toInt();
    final busy = id != null && _busyIds.contains(id);
    final imageUrl = _imageUrlOf(ticket);
    final phone = (parsed['phone'] ?? user['phone'] ?? '').toString();
    final created = ticket['created_at']?.toString() ?? '';
    final ticketNo = ticket['ticket_number']?.toString() ?? '';

    return Container(
      decoration: surfaces.cardDecoration(radius: 14),
      padding: EdgeInsets.symmetric(
        horizontal: AdminBreakpoints.cardPadding(context),
        vertical: AdminBreakpoints.cardPadding(context) - 2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tx(ticket['subject']?.toString() ?? '-'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 14.5,
                        color: surfaces.textPrimary,
                      ),
                    ),
                    if (ticketNo.isNotEmpty || created.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        tx([if (ticketNo.isNotEmpty) ticketNo, if (created.isNotEmpty) created].join('  •  ')),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: surfaces.textTertiary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              StatusBadge(status: status, lang: widget.lang),
            ],
          ),
          const SizedBox(height: 10),
          _ticketMetaLine(
            tx('کڕیار'),
            tx(user['name']?.toString() ?? '-'),
          ),
          const SizedBox(height: 4),
          _ticketMetaLine(
            tx('مۆبایل'),
            IraqPhoneFormatter.display(phone.isEmpty ? '-' : phone),
            ltr: phone.isNotEmpty,
          ),
          const SizedBox(height: 4),
          _ticketMetaLine(tx('ناونیشان'), tx(parsed['address']?.toString() ?? '-')),
          if ((parsed['notes']?.toString() ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              tx(parsed['notes'].toString()),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: surfaces.textSecondary),
            ),
          ],
          if (imageUrl != null) ...[
            const SizedBox(height: 10),
            InkWell(
              onTap: () => _openImage(imageUrl),
              borderRadius: BorderRadius.circular(10),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320, maxHeight: 140),
                  child: Image.network(
                    imageUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => ColoredBox(
                      color: surfaces.chipFill,
                      child: Center(child: Text(tx('نەتوانرا وێنە باربکرێت'))),
                    ),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () => _showDetails(ticket),
                child: Text(tx('وردەکاری'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
              ),
              if (imageUrl != null)
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () => _openImage(imageUrl),
                  child: Text(tx('وێنە'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                ),
              if (status == 'open')
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: RegaColors.orange,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: busy ? null : () => _accept(ticket),
                  child: busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : Text(tx('قبوڵکردن'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                ),
              if (status == 'in_progress')
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: RegaColors.emeraldDark,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: busy ? null : () => _resolve(ticket),
                  child: Text(tx('تەواوکردن'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _ticketMetaLine(String label, String value, {bool ltr = false}) {
    final surfaces = AdminSurfaces.of(context);
    final valueWidget = Text(
      tx(value),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: surfaces.textPrimary),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 72,
          child: Text(
            label,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: surfaces.textTertiary),
          ),
        ),
        Expanded(
          child: ltr
              ? Directionality(textDirection: TextDirection.ltr, child: valueWidget)
              : valueWidget,
        ),
      ],
    );
  }
}
