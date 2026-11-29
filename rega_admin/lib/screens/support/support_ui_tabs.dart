part of '../support_settings_screen.dart';

mixin _SupportSettingsScreenUiTabs on _SupportSettingsScreenStateAccess {
  // ============================================================================
  // 3. DYNAMIC CONTENT SWITCHER
  // ============================================================================
  Widget _buildActiveSubTabContent() {
    switch (_s._selectedSubTab) {
      case 0:
        return Column(
          children: [
            _s._buildExcelBackupCard(),
            const SizedBox(height: 20),
            _s._buildTopCardsRow(),
            const SizedBox(height: 20),
            _s._buildBottomCardsRow(),
          ],
        );
      case 1:
        return _buildAccountTab();
      case 2:
        return _buildNotificationsTab();
      case 3:
        return _buildPaymentsTab();
      case 4:
        return _buildSecurityTab();
      case 5:
        return CatalogZonesScreen(
          key: const ValueKey('settings-app-categories'),
          api: widget.api,
          lang: widget.lang,
          mode: CatalogZonesMode.categories,
        );
      case 6:
        return MarketingScreen(
          key: const ValueKey('settings-customer-notifications'),
          api: widget.api,
          lang: widget.lang,
          mode: MarketingMode.notifications,
        );
      case 7:
        return MarketingScreen(
          key: const ValueKey('settings-coupons-ads'),
          api: widget.api,
          lang: widget.lang,
        );
      default:
        return _buildPaymentsTab();
    }
  }

  // ----------------------------------------------------------------------------
  // TAB 1: هەژمار (Account)
  // ----------------------------------------------------------------------------
  Widget _buildAccountTab() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final top = constraints.maxWidth >= AdminBreakpoints.tablet
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: _s._buildCompanyInfoCard()),
                  const SizedBox(width: 20),
                  Expanded(flex: 2, child: _buildAdminProfileCard()),
                ],
              )
            : Column(
                children: [
                  _s._buildCompanyInfoCard(),
                  const SizedBox(height: 20),
                  _buildAdminProfileCard(),
                ],
              );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            top,
            const SizedBox(height: 20),
            _buildAdminStaffCard(),
          ],
        );
      },
    );
  }

  Widget _buildAdminStaffCard() {
    return Container(
      padding: EdgeInsets.all(_s._cardPad),
      decoration: BoxDecoration(
        color: _s._cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: RC.bg(Color(0xFFF1F5F9))),
        boxShadow: [
          BoxShadow(
            color: RC.bg(Colors.black).withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                tx('هەژمارەکانی ئەدمین'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: RC.fg(Color(0xFF111827)),
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _s._loadAdminStaff,
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: Text(tx('نوێکردنەوە')),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: RC.bg(Color(0xFFEA580C)),
                      foregroundColor: RC.fg(Colors.white),
                    ),
                    onPressed: () => _s._showCreateAdminDialog(),
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                    label: Text(tx('دروستکردنی ئەدمین')),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            tx('دەتوانیت هەژماری ئەدمین دروست بکەیت — چوونە ژوورەوە بە ئیمەیڵ و وشەی نهێنی.'),
            style: TextStyle(fontSize: 12, color: RC.fg(Color(0xFF64748B)), fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 14),
          if (_s._loadingStaff)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator(color: RC.bg(Color(0xFFEA580C)))),
            )
          else if (_s._adminStaff.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(tx('هیچ هەژماری ئەدمین نەدۆزرایەوە'), textAlign: TextAlign.center),
            )
          else
            ..._s._adminStaff.map((staff) {
              final id = staff['id'] as int;
              final active = staff['is_active'] != false;
              final statusPill = Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: active ? RC.bg(Color(0xFFDCFCE7)) : RC.bg(Color(0xFFFEE2E2)),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  tx(active ? 'چالاک' : 'ناچالاک'),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: active ? RC.bg(Color(0xFF16A34A)) : RC.bg(Color(0xFFDC2626)),
                  ),
                ),
              );
              final editBtn = IconButton(
                constraints: const BoxConstraints.tightFor(width: 36, height: 36),
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                tooltip: tx('دەستکاری'),
                onPressed: () => _s._showCreateAdminDialog(existing: staff),
                icon: Icon(Icons.edit_rounded, size: 19, color: RC.fg(Color(0xFF334155))),
              );
              final toggleBtn = IconButton(
                constraints: const BoxConstraints.tightFor(width: 36, height: 36),
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                tooltip: txn(active ? 'ناچالاککردن' : 'چالاککردن'),
                onPressed: () async {
                  try {
                    await widget.api.toggleAdminStaffActive(id);
                    await _s._loadAdminStaff();
                    _s._showSnack('دۆخی هەژمار نوێکرایەوە');
                  } catch (e) {
                    _s._showSnack(e.toString(), error: true);
                  }
                },
                icon: Icon(
                  active ? Icons.toggle_on_rounded : Icons.toggle_off_rounded,
                  color: active ? RC.fg(Color(0xFF16A34A)) : RC.bg(Color(0xFF94A3B8)),
                  size: 28,
                ),
              );
              final deleteBtn = IconButton(
                constraints: const BoxConstraints.tightFor(width: 36, height: 36),
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                tooltip: tx('سڕینەوە'),
                onPressed: () async {
                  final name = staff['name']?.toString() ?? '';
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (dCtx) => AlertDialog(
                      insetPadding: AdminBreakpoints.dialogInset(dCtx),
                      contentPadding: AdminBreakpoints.dialogContentPadding(dCtx),
                      actionsOverflowButtonSpacing: 8,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                      title: Text(
                        tx('سڕینەوەی ئەدمین؟'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w900),
                      ),
                      content: Text(tx('دڵنیایت دەتەوێت «$name» بسڕیتەوە؟')),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(dCtx, false), child: Text(tx('پاشگەزبوونەوە'))),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: RC.bg(Color(0xFFDC2626)),
                            foregroundColor: RC.fg(Colors.white),
                          ),
                          onPressed: () => Navigator.pop(dCtx, true),
                          child: Text(tx('سڕینەوە')),
                        ),
                      ],
                    ),
                  );
                  if (ok != true) return;
                  try {
                    await widget.api.deleteAdminStaff(id);
                    await _s._loadAdminStaff();
                    _s._showSnack('هەژماری ئەدمین سڕایەوە ✅');
                  } catch (e) {
                    _s._showSnack(e.toString(), error: true);
                  }
                },
                icon: Icon(Icons.delete_forever_rounded, size: 20, color: RC.fg(Color(0xFFDC2626))),
              );

              return LayoutBuilder(
                builder: (context, staffC) {
                  final compact = staffC.maxWidth < 620;
                  final infoRow = Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: RC.bg(Color(0xFFFFEDD5)),
                        child: Icon(
                          Icons.admin_panel_settings_rounded,
                          color: active ? RC.fg(Color(0xFFEA580C)) : RC.bg(Color(0xFF94A3B8)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tx(staff['name']?.toString() ?? ''),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5),
                            ),
                            Text(
                              tx('${staff['phone'] ?? ''} • ئەدمین'
                              '${staff['email'] != null ? ' • ${staff['email']}' : ''}'),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11.5, color: RC.fg(Color(0xFF64748B)), fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      statusPill,
                    ],
                  );
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: _s._mutedFill,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _s._borderColor),
                    ),
                    child: compact
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              infoRow,
                              const SizedBox(height: 6),
                              Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: Wrap(
                                  spacing: 4,
                                  children: [editBtn, toggleBtn, deleteBtn],
                                ),
                              ),
                            ],
                          )
                        : Row(
                            children: [
                              Expanded(child: infoRow),
                              const SizedBox(width: 4),
                              editBtn,
                              toggleBtn,
                              deleteBtn,
                            ],
                          ),
                  );
                },
              );
            }),
        ],
      ),
    );
  }

  Widget _buildAdminProfileCard() {
    return Container(
      padding: EdgeInsets.all(_s._cardPad),
      decoration: BoxDecoration(
        color: _s._cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: RC.bg(Color(0xFFF1F5F9))),
        boxShadow: [
          BoxShadow(
            color: RC.bg(Colors.black).withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tx('هەژماری بەڕێوەبەر'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: RC.fg(Color(0xFF111827)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: RC.bg(Color(0xFFFFF7ED)),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.person_rounded, color: RC.fg(Color(0xFFEA580C)), size: 20),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Center(
            child: Stack(
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: RC.bg(Color(0xFFFFF7ED)),
                    shape: BoxShape.circle,
                    border: Border.all(color: RC.bg(Color(0xFFFFEDD5)), width: 2),
                  ),
                  child: Center(
                    child: Icon(Icons.admin_panel_settings_rounded, color: RC.fg(Color(0xFFEA580C)), size: 36),
                  ),
                ),
                PositionedDirectional(
                  bottom: 0,
                  end: 0,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: RC.bg(Color(0xFF16A34A)),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.check, color: RC.fg(Colors.white), size: 12),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: Text(
              tx('سەرپەرشتیاری گشتی سیستەم'),
              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900, color: RC.fg(Color(0xFF0F172A))),
            ),
          ),
          const SizedBox(height: 2),
          Center(
            child: Text(
              tx('admin@rega.krd • ناوەندی ئۆپەرەیشن'),
              style: TextStyle(fontSize: 11.5, color: RC.fg(Color(0xFF64748B)), fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 20),
          Divider(height: 1, color: RC.bg(Color(0xFFF1F5F9))),
          const SizedBox(height: 14),
          _buildInfoRow('دەسەڵات:', 'بەڕێوەبەری سەرەکی (Superadmin)'),
          const SizedBox(height: 10),
          _buildInfoRow('ناوەند:', 'ناوەندی ئۆپەرەیشنی کەلار • گەرمیان'),
          const SizedBox(height: 10),
          _buildInfoRow('دۆخ:', 'چالاک (Online)'),
          const SizedBox(height: 10),
          _buildInfoRow('دواهەمین چوونەژوورەوە:', 'ئەمڕۆ • 09:20'),
        ],
      ),
    );
  }

  // ----------------------------------------------------------------------------
  // TAB 2: ئاگادارکردنەوە (Notifications)
  // ----------------------------------------------------------------------------
  Widget _buildNotificationsTab() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= AdminBreakpoints.tablet;
        return Column(
          children: [
            if (isWide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: _s._buildNotificationsSettingsCard()),
                  const SizedBox(width: 20),
                  Expanded(flex: 3, child: _buildNotificationChannelsCard()),
                ],
              )
            else ...[
              _s._buildNotificationsSettingsCard(),
              const SizedBox(height: 20),
              _buildNotificationChannelsCard(),
            ],
          ],
        );
      },
    );
  }

  Widget _buildNotificationChannelsCard() {
    return Container(
      padding: EdgeInsets.all(_s._cardPad),
      decoration: BoxDecoration(
        color: _s._cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: RC.bg(Color(0xFFF1F5F9))),
        boxShadow: [
          BoxShadow(
            color: RC.bg(Colors.black).withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tx('کەناڵەکانی ناردنی ئاگاداری'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: RC.fg(Color(0xFF111827)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: RC.bg(Color(0xFFFFF7ED)),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.ring_volume_rounded, color: RC.fg(Color(0xFFEA580C)), size: 20),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _buildGatewayRow(
            title: tx('دەنگی ئاگادارکردنەوە لە وێبدا'),
            subtitle: tx('لێدانی زەنگ لە کاتی هاتنی داواکاریی نوێ'),
            icon: Icons.volume_up_rounded,
            value: _s._notifySound,
            onChanged: (v) => setState(() => _s._notifySound = v),
          ),
          Divider(height: 16, color: RC.bg(Color(0xFFF1F5F9))),
          _buildGatewayRow(
            title: tx('ئاگاداری کڕیارە نوێیەکان'),
            subtitle: tx('ئاگادارکردنەوە لە کاتی دروستکردنی هەژماری نوێ'),
            icon: Icons.person_add_rounded,
            value: _s._notifyNewCustomer,
            onChanged: (v) => setState(() => _s._notifyNewCustomer = v),
          ),
          Divider(height: 16, color: RC.bg(Color(0xFFF1F5F9))),
          _buildGatewayRow(
            title: tx('ئاگاداری نامەی کورت (SMS)'),
            subtitle: tx('ناردنی SMS بۆ داواکارییە هەستیارەکان'),
            icon: Icons.sms_outlined,
            value: _s._notifySms,
            onChanged: (v) => setState(() => _s._notifySms = v),
          ),
          Divider(height: 16, color: RC.bg(Color(0xFFF1F5F9))),
          _buildGatewayRow(
            title: tx('ئاگاداری کێشەی سیستەم'),
            subtitle: tx('ئاگاداری ڕاستەوخۆ لە کاتی لەکارکەوتن یان پەستانی بەرز'),
            icon: Icons.warning_amber_rounded,
            value: _s._notifySystemAlert,
            onChanged: (v) => setState(() => _s._notifySystemAlert = v),
          ),
          const SizedBox(height: 18),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: RC.bg(Color(0xFFEA580C)),
              foregroundColor: RC.fg(Colors.white),
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => _s._showSaveFeedback('ڕێکخستنەکانی کەناڵەکانی ئاگادارکردنەوە پاشەکەوت کران'),
            child: Text(tx('پاشەکەوتکردن'), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------------------------
  // TAB 3: پارەدان (Payments & Fees) - The Tab User Clicked!
  // ----------------------------------------------------------------------------
  Widget _buildPaymentsTab() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= AdminBreakpoints.tablet;
        final stackBanner = constraints.maxWidth < 640;

        final bannerIcon = Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: RC.bg(Color(0xFFEA580C)),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(Icons.payments_rounded, color: RC.fg(Colors.white), size: 26),
        );
        final bannerTextCol = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tx('ڕێکخستنەکانی پارەدان و دەروازە داراییەکان'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w900,
                color: RC.fg(Color(0xFF0F172A)),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              tx('دیاریکردنی کرێی گەیاندن، کۆمیسیۆنی فرۆشیاران، شێوازەکانی پارەدان و کاتی خولی پارەدان'),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: RC.fg(Color(0xFF64748B)),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        );
        final bannerSaveBtn = ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: RC.bg(Color(0xFFEA580C)),
            foregroundColor: RC.fg(Colors.white),
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          onPressed: () => _s._saveDeliveryAndPlatformSettings('ڕێکخستنەکانی پارەدان نوێکرانەوە'),
          icon: const Icon(Icons.save_rounded, size: 18),
          label: Text(
            tx('پاشەکەوتکردن'),
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900),
          ),
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Top Highlights Banner
            Container(
              padding: EdgeInsets.all(_s._cardPad),
              decoration: BoxDecoration(
                color: RC.bg(Color(0xFFFFF7ED)),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: RC.bg(Color(0xFFFFEDD5))),
              ),
              child: stackBanner
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            bannerIcon,
                            const SizedBox(width: 12),
                            Expanded(child: bannerTextCol),
                          ],
                        ),
                        const SizedBox(height: 12),
                        bannerSaveBtn,
                      ],
                    )
                  : Row(
                      children: [
                        bannerIcon,
                        const SizedBox(width: 16),
                        Expanded(child: bannerTextCol),
                        const SizedBox(width: 12),
                        bannerSaveBtn,
                      ],
                    ),
            ),
            const SizedBox(height: 20),

            // Main Two-column Grid
            if (isWide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: _s._buildPaymentFeesCard()),
                  const SizedBox(width: 20),
                  Expanded(flex: 3, child: _buildPaymentGatewaysCard()),
                ],
              )
            else ...[
              _s._buildPaymentFeesCard(),
              const SizedBox(height: 20),
              _buildPaymentGatewaysCard(),
            ],
            const SizedBox(height: 20),

            // Payouts & Currencies Card
            _buildPayoutAndCurrencyCard(),
          ],
        );
      },
    );
  }

  Widget _buildPaymentGatewaysCard() {
    return Container(
      padding: EdgeInsets.all(_s._cardPad),
      decoration: BoxDecoration(
        color: _s._cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: RC.bg(Color(0xFFF1F5F9))),
        boxShadow: [
          BoxShadow(
            color: RC.bg(Colors.black).withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tx('شێوازەکانی پارەدان و دەروازەکان'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: RC.fg(Color(0xFF111827)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: RC.bg(Color(0xFFFFF7ED)),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.account_balance_rounded, color: RC.fg(Color(0xFFEA580C)), size: 20),
              ),
            ],
          ),
          const SizedBox(height: 18),

          _buildGatewayRow(
            title: tx('کاش لە کاتی گەیاندن (COD)'),
            subtitle: tx('تەنها شێوازی پارەدان چالاکە — پارە بە کاش لە کاتی ڕادەستکردن'),
            icon: Icons.money_rounded,
            value: _s._enableCod,
            onChanged: null,
          ),
        ],
      ),
    );
  }

  Widget _buildPayoutAndCurrencyCard() {
    return Container(
      padding: EdgeInsets.all(_s._cardPad),
      decoration: BoxDecoration(
        color: _s._cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: RC.bg(Color(0xFFF1F5F9))),
        boxShadow: [
          BoxShadow(
            color: RC.bg(Colors.black).withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tx('دراوی سیستەم و خشتەی وەرگرتن (Payouts & Currency)'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: RC.fg(Color(0xFF111827)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: RC.bg(Color(0xFFF1F5F9)),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.currency_exchange_rounded, color: RC.fg(Color(0xFF334155)), size: 20),
              ),
            ],
          ),
          const SizedBox(height: 20),

          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 1040
                  ? 4
                  : (constraints.maxWidth >= 560 ? 2 : 1);
              final fieldW = AdminBreakpoints.cardWidth(constraints.maxWidth, cols, 16);
              Widget field(Widget child) => SizedBox(width: fieldW, child: child);
              final saveBtn = ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: RC.bg(Color(0xFFEA580C)),
                  foregroundColor: RC.fg(Colors.white),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () => _s._saveDeliveryAndPlatformSettings('ڕێکخستنەکانی دارایی و دراو نوێکرانەوە'),
                icon: const Icon(Icons.check_circle_rounded, size: 18),
                label: Text(tx('پاشەکەوتکردنی ڕێکخستنەکانی خشتەی پارەدان'), style: const TextStyle(fontWeight: FontWeight.w900)),
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    children: [
                      field(
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(tx('دراوی سەرەکی'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: RC.fg(Color(0xFF475569)))),
                            const SizedBox(height: 6),
                            Container(
                              constraints: const BoxConstraints(minHeight: 40),
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              decoration: BoxDecoration(
                                color: _s._mutedFill,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: _s._borderColor),
                              ),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: _s._primaryCurrency,
                                  isExpanded: true,
                                  items: [
                                    DropdownMenuItem(
                                      value: 'دیناری عێراقی',
                                      child: Text(tx('دیناری عێراقی'), maxLines: 1, overflow: TextOverflow.ellipsis),
                                    ),
                                    DropdownMenuItem(
                                      value: 'دۆلاری ئەمریکی',
                                      child: Text(tx('دۆلاری ئەمریکی'), maxLines: 1, overflow: TextOverflow.ellipsis),
                                    ),
                                  ],
                                  onChanged: (v) => setState(() => _s._primaryCurrency = v ?? 'دیناری عێراقی'),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      field(
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(tx('خولی پارەدان بە فرۆشیاران'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: RC.fg(Color(0xFF475569)))),
                            const SizedBox(height: 6),
                            Container(
                              constraints: const BoxConstraints(minHeight: 40),
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              decoration: BoxDecoration(
                                color: _s._mutedFill,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: _s._borderColor),
                              ),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: _s._payoutSchedule,
                                  isExpanded: true,
                                  items: [
                                    DropdownMenuItem(
                                      value: 'هەفتانە',
                                      child: Text(AppStrings.tr('payout_weekly', widget.lang), maxLines: 1, overflow: TextOverflow.ellipsis),
                                    ),
                                    DropdownMenuItem(
                                      value: 'ڕۆژانە',
                                      child: Text(tx(widget.lang == 'en' ? 'Daily' : (widget.lang == 'ar' ? 'يومي' : 'ڕۆژانە')), maxLines: 1, overflow: TextOverflow.ellipsis),
                                    ),
                                    DropdownMenuItem(
                                      value: 'مانگانە',
                                      child: Text(AppStrings.tr('payout_monthly', widget.lang), maxLines: 1, overflow: TextOverflow.ellipsis),
                                    ),
                                  ],
                                  onChanged: (v) => setState(() => _s._payoutSchedule = v ?? 'هەفتانە'),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      field(
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(tx('کەمترین باڵانس بۆ کێشانەوەی شۆفێران'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: RC.fg(Color(0xFF475569)))),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _s._driverMinPayoutCtrl,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                suffixText: tx('دینار'),
                                filled: true,
                                fillColor: _s._mutedFill,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: RC.bg(Color(0xFFE2E8F0)))),
                                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: RC.bg(Color(0xFFE2E8F0)))),
                              ),
                            ),
                          ],
                        ),
                      ),
                      field(
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(tx('کەمترین باڵانس بۆ کێشانەوەی فرۆشیاران'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: RC.fg(Color(0xFF475569)))),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _s._vendorMinPayoutCtrl,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                suffixText: tx('دینار'),
                                filled: true,
                                fillColor: _s._mutedFill,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: RC.bg(Color(0xFFE2E8F0)))),
                                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: RC.bg(Color(0xFFE2E8F0)))),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  if (constraints.maxWidth < 560)
                    saveBtn
                  else
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: saveBtn,
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------------------------
  // TAB 4: ئاسایش (Security)
  // ----------------------------------------------------------------------------
  Widget _buildSecurityTab() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= AdminBreakpoints.tablet;
        return Column(
          children: [
            if (isWide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: _s._buildSecurityRolesCard()),
                  const SizedBox(width: 20),
                  Expanded(flex: 3, child: _buildSecurityPasswordCard()),
                ],
              )
            else ...[
              _s._buildSecurityRolesCard(),
              const SizedBox(height: 20),
              _buildSecurityPasswordCard(),
            ],
          ],
        );
      },
    );
  }

  Widget _buildSecurityPasswordCard() {
    return Container(
      padding: EdgeInsets.all(_s._cardPad),
      decoration: BoxDecoration(
        color: _s._cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: RC.bg(Color(0xFFF1F5F9))),
        boxShadow: [
          BoxShadow(
            color: RC.bg(Colors.black).withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tx('ئاسایشی وشەی نهێنی و هەژمار'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: RC.fg(Color(0xFF111827)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: RC.bg(Color(0xFFFFF7ED)),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.lock_outline_rounded, color: RC.fg(Color(0xFFEA580C)), size: 20),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _buildGatewayRow(
            title: tx('سەلماندنی دوو قۆناغی (2FA)'),
            subtitle: tx('پاراستنی هەژماری ئەدمین لە ڕێگەی کۆدی کاتی'),
            icon: Icons.phonelink_lock_rounded,
            value: _s._twoFactorAuth,
            onChanged: (v) => setState(() => _s._twoFactorAuth = v),
          ),
          Divider(height: 16, color: RC.bg(Color(0xFFF1F5F9))),
          _buildGatewayRow(
            title: tx('چوونەدەرەوەی خۆکار کاتی بێدەنگی'),
            subtitle: tx('چوونەدەرەوە لەدوای ١٥ خولەک بێچالاکی'),
            icon: Icons.timer_outlined,
            value: _s._autoLogoutIdle,
            onChanged: (v) => setState(() => _s._autoLogoutIdle = v),
          ),
          Divider(height: 20, color: RC.bg(Color(0xFFF1F5F9))),
          Text(tx('گۆڕینی وشەی نهێنی ئەدمین'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: RC.fg(Color(0xFF1E293B)))),
          const SizedBox(height: 10),
          _buildPasswordInput(label: tx('وشەی نهێنی ئێستا'), controller: _s._currentPassCtrl),
          const SizedBox(height: 8),
          _buildPasswordInput(label: tx('وشەی نهێنی نوێ'), controller: _s._newPassCtrl),
          const SizedBox(height: 8),
          _buildPasswordInput(label: tx('دووبارەکردنەوەی وشەی نهێنی'), controller: _s._confirmPassCtrl),
          const SizedBox(height: 18),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: RC.bg(Color(0xFFEA580C)),
              foregroundColor: RC.fg(Colors.white),
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () {
              _s._currentPassCtrl.clear();
              _s._newPassCtrl.clear();
              _s._confirmPassCtrl.clear();
              _s._showSaveFeedback('ڕێکخستنەکانی ئاسایش بە سەرکەوتوویی نوێکرانەوە');
            },
            child: Text(tx('پاشەکەوتکردنی ئاسایش'), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }

  Widget _buildPasswordInput({required String label, required TextEditingController controller}) {
    bool obscure = true;
    return StatefulBuilder(
      builder: (ctx, setFieldState) => TextField(
        controller: controller,
        obscureText: obscure,
        decoration: InputDecoration(
          hintText: txn(label),
          hintStyle: TextStyle(fontSize: 12, color: RC.fg(Color(0xFF94A3B8))),
          filled: true,
          fillColor: _s._mutedFill,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          suffixIcon: IconButton(
            onPressed: () => setFieldState(() => obscure = !obscure),
            icon: Icon(
              obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
              size: 18,
              color: RC.fg(Color(0xFF94A3B8)),
            ),
          ),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: RC.bg(Color(0xFFE2E8F0)))),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: RC.bg(Color(0xFFE2E8F0)))),
        ),
      ),
    );
  }

  Widget _buildGatewayRow({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool value,
    ValueChanged<bool>? onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: value ? RC.bg(Color(0xFFFFF7ED)) : RC.bg(Color(0xFFF1F5F9)),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: value ? RC.fg(Color(0xFFEA580C)) : RC.bg(Color(0xFF94A3B8)), size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tx(title),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: value ? RC.bg(Color(0xFF0F172A)) : RC.bg(Color(0xFF64748B)),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  tx(subtitle),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: RC.fg(Color(0xFF94A3B8)), fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Switch(
            value: value,
            activeThumbColor: RC.bg(Color(0xFFEA580C)),
            activeTrackColor: RC.bg(Color(0xFFFFEDD5)),
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: Text(
            tx(label),
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: RC.fg(Color(0xFF64748B))),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 3,
          child: Text(
            tx(value),
            textAlign: TextAlign.end,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: RC.fg(Color(0xFF0F172A))),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
