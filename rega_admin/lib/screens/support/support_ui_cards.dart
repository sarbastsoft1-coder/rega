part of '../support_settings_screen.dart';

mixin _SupportSettingsScreenUiCards on _SupportSettingsScreenStateAccess {
  // ============================================================================
  // 4. TOP ROW OF CARDS: زانیاریی دامەزراوە (Right) & ڕێکخستنی دلیڤەری (Left)
  // ============================================================================
  Widget _buildTopCardsRow() {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= AdminBreakpoints.tablet) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Card 1 (Right): زانیاریی دامەزراوە (Company Info - flex 3)
              Expanded(flex: 3, child: _buildCompanyInfoCard()),
              const SizedBox(width: 20),

              // Card 2 (Left): ڕێکخستنی دلیڤەری (Delivery Settings - flex 2)
              Expanded(flex: 2, child: _buildDeliverySettingsCard()),
            ],
          );
        } else {
          return Column(
            children: [
              _buildCompanyInfoCard(),
              const SizedBox(height: 20),
              _buildDeliverySettingsCard(),
            ],
          );
        }
      },
    );
  }

  // Card 1: زانیاریی دامەزراوە
  Widget _buildCompanyInfoCard() {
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
          // Header with Office/Apartment Icon
          Row(
            children: [
              Expanded(
                child: Text(
                  tx('زانیاریی دامەزراوە'),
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
                child: Icon(Icons.apartment_rounded, color: RC.fg(Color(0xFF334155)), size: 20),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Field 1: ناوی پلاتفۆرم
          _buildSettingsInputField(label: tx('ناوی پلاتفۆرم'), controller: _s._platformNameCtrl),
          const SizedBox(height: 14),

          // Field 2: ژمارەی پەیوەندی (Call)
          _buildSettingsInputField(label: tx('تەلەفۆن (Contact)'), controller: _s._phoneCtrl, isPhone: true),
          const SizedBox(height: 14),

          // WhatsApp / Telegram shown to blocked users
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: RC.bg(Color(0xFFFEF3C7)),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: RC.bg(Color(0xFFF59E0B)).withValues(alpha: 0.35)),
            ),
            child: Text(
              tx('ئەم ژمارانە پیشان دەدرێن بۆ کڕیار / شۆفێر / فرۆشیار کاتێک هەژمارەکەیان مسدود دەکەیت، و هەروەها لە دیالۆگی تۆمارکردنی فرۆشگای نوێ لە ئەپی فرۆشیار (WhatsApp / Telegram / تەلەفۆن).'),
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, height: 1.4, color: RC.fg(Color(0xFF92400E))),
            ),
          ),
          _buildSettingsInputField(label: 'WhatsApp', controller: _s._whatsappCtrl, isPhone: true),
          const SizedBox(height: 14),
          _buildSettingsInputField(label: tx('Telegram ژمارە'), controller: _s._telegramCtrl, isPhone: true),
          const SizedBox(height: 14),
          _buildSettingsInputField(label: tx('Telegram یوزەرنەیم'), controller: _s._telegramUserCtrl),
          const SizedBox(height: 14),

          // Field 3: ئیمەیڵ
          _buildSettingsInputField(label: tx('ئیمەیڵ'), controller: _s._emailCtrl),
          const SizedBox(height: 14),

          // Legacy single-circle fallback — full multi-city GPS is managed under شارەکانی کار.
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              tx('ناوەندی legacy (بۆ ئەپە کۆنەکان). شارەکانی کار لە بەشی کڕیار → شارەکانی کار ڕێکبخە.'),
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: RC.fg(Color(0xFF92400E))),
            ),
          ),
          _buildLabeledField(
            label: 'شار',
            field: Container(
              constraints: const BoxConstraints(minHeight: 40),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: _s._cardColor,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _s._borderColor),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int?>(
                  value: _s._legacyCityId,
                  isExpanded: true,
                  icon: Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: RC.fg(Color(0xFF64748B))),
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: RC.fg(Color(0xFF334155))),
                  items: _s._serviceCities.isEmpty
                      ? [
                          DropdownMenuItem(
                            value: null,
                            child: Text(tx(_s._selectedCity), maxLines: 1, overflow: TextOverflow.ellipsis),
                          ),
                        ]
                      : _s._serviceCities.map((c) {
                          return DropdownMenuItem(
                            value: (c['id'] as num).toInt(),
                            child: Text(
                              tx(c['name_ku']?.toString() ?? ''),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                  onChanged: (v) {
                    setState(() {
                      _s._legacyCityId = v;
                      for (final c in _s._serviceCities) {
                        if ((c['id'] as num?)?.toInt() == v) {
                          _s._selectedCity = c['name_ku']?.toString() ?? _s._selectedCity;
                          final km = (c['radius_km'] as num?)?.toInt();
                          if (km != null) _s._selectedDistance = _SupportSettingsScreenState._kmToDistanceLabel(km);
                          break;
                        }
                      }
                    });
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Save Button: پاشەکەوتکردن (includes WhatsApp / Telegram contact numbers)
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: RC.bg(Color(0xFFEA580C)),
              foregroundColor: RC.fg(Colors.white),
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => _s._saveDeliveryAndPlatformSettings('ژمارەکانی پەیوەندی (تەلەفۆن / WhatsApp / Telegram)'),
            child: Text(tx('پاشەکەوتکردن'), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }

  // Card 2: ڕێکخستنی دلیڤەری
  Widget _buildDeliverySettingsCard() {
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
          // Header with Delivery Truck Icon
          Row(
            children: [
              Expanded(
                child: Text(
                  tx('ڕێکخستنی دلیڤەری'),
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
                  color: RC.bg(Color(0xFFDCFCE7)),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.local_shipping_rounded, color: RC.fg(Color(0xFF16A34A)), size: 20),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Field 1: مەودای گەیاندن
          _buildLabeledField(
            label: 'مەودای گەیاندن',
            field: Container(
              constraints: const BoxConstraints(minHeight: 40),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: _s._cardColor,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _s._borderColor),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _s._selectedDistance,
                  isExpanded: true,
                  icon: Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: RC.fg(Color(0xFF64748B))),
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: RC.fg(Color(0xFF334155))),
                  items: [
                    DropdownMenuItem(value: '٥ کیلۆمەتر', child: Text(tx('٥ کیلۆمەتر'), maxLines: 1, overflow: TextOverflow.ellipsis)),
                    DropdownMenuItem(value: '١٠ کیلۆمەتر', child: Text(tx('١٠ کیلۆمەتر'), maxLines: 1, overflow: TextOverflow.ellipsis)),
                    DropdownMenuItem(value: '١٥ کیلۆمەتر', child: Text(tx('١٥ کیلۆمەتر'), maxLines: 1, overflow: TextOverflow.ellipsis)),
                    DropdownMenuItem(value: '٢٠ کیلۆمەتر', child: Text(tx('٢٠ کیلۆمەتر'), maxLines: 1, overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) => setState(() => _s._selectedDistance = v ?? '١٠ کیلۆمەتر'),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Field 2: کاتی کارکردن with Clock Icon
          _buildLabeledField(
            label: 'کاتی کارکردن',
            field: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: _s._cardColor,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _s._borderColor),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _s._hoursCtrl,
                      textAlign: TextAlign.start,
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: RC.fg(Color(0xFF334155))),
                      decoration: const InputDecoration(border: InputBorder.none, isDense: true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(Icons.access_time_rounded, size: 16, color: RC.fg(Color(0xFF64748B))),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Row 3: وەرگرتنی داواکاری چالاکە (Switch)
          Row(
            children: [
              Expanded(
                child: Text(
                  tx('وەرگرتنی داواکاری چالاکە'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: RC.fg(Color(0xFF334155))),
                ),
              ),
              const SizedBox(width: 8),
              Switch(
                value: _s._acceptOrders,
                activeThumbColor: RC.bg(Color(0xFFEA580C)),
                activeTrackColor: RC.bg(Color(0xFFFFEDD5)),
                onChanged: (v) => setState(() => _s._acceptOrders = v),
              ),
            ],
          ),
          const SizedBox(height: 18),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: RC.bg(Color(0xFFEA580C)),
              foregroundColor: RC.fg(Colors.white),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            onPressed: () => _s._saveDeliveryAndPlatformSettings('ڕێکخستنەکانی دلیڤەری پاشەکەوت کران'),
            child: Text(tx('پاشەکەوتکردنی ڕێکخستنی دلیڤەری'), style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }

  // ============================================================================
  // 4. BOTTOM ROW OF CARDS: ئاسایش (Right), پارەدان (Middle), ئاگادارکردنەوەکان (Left)
  // ============================================================================
  Widget _buildBottomCardsRow() {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 1180) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Card 3 (Right): ئاسایش و دەسەڵات (flex 3)
              Expanded(flex: 3, child: _buildSecurityRolesCard()),
              const SizedBox(width: 16),

              // Card 4 (Middle): پارەدان و کرێ (flex 3)
              Expanded(flex: 3, child: _buildPaymentFeesCard()),
              const SizedBox(width: 16),

              // Card 5 (Left): ئاگادارکردنەوەکان (flex 3)
              Expanded(flex: 3, child: _buildNotificationsSettingsCard()),
            ],
          );
        }
        if (constraints.maxWidth >= 740) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _buildSecurityRolesCard()),
                  const SizedBox(width: 16),
                  Expanded(child: _buildPaymentFeesCard()),
                ],
              ),
              const SizedBox(height: 16),
              _buildNotificationsSettingsCard(),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildSecurityRolesCard(),
            const SizedBox(height: 16),
            _buildPaymentFeesCard(),
            const SizedBox(height: 16),
            _buildNotificationsSettingsCard(),
          ],
        );
      },
    );
  }

  // Card 3: ئاسایش و دەسەڵات (Security & Roles)
  Widget _buildSecurityRolesCard() {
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
          // Header with Shield Icon
          Row(
            children: [
              Expanded(
                child: Text(
                  tx('ئاسایش و دەسەڵات'),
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
                  color: RC.bg(Color(0xFFDCFCE7)),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.shield_outlined, color: RC.fg(Color(0xFF16A34A)), size: 20),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Field 1: ڕۆڵەکانی کارگێڕی
          _buildLabeledField(
            label: 'ڕۆڵەکانی کارگێڕی',
            field: Container(
              constraints: const BoxConstraints(minHeight: 40),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: _s._cardColor,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _s._borderColor),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _s._selectedRole,
                  isExpanded: true,
                  icon: Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: RC.fg(Color(0xFF64748B))),
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: RC.fg(Color(0xFF334155))),
                  items: [
                    DropdownMenuItem(value: 'بەڕێوەبەر', child: Text(tx('بەڕێوەبەر'), maxLines: 1, overflow: TextOverflow.ellipsis)),
                    DropdownMenuItem(value: 'کارمەندی پشتگیری', child: Text(tx('کارمەندی پشتگیری'), maxLines: 1, overflow: TextOverflow.ellipsis)),
                    DropdownMenuItem(value: 'چاودێر', child: Text(tx('چاودێر'), maxLines: 1, overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) => setState(() => _s._selectedRole = v ?? 'بەڕێوەبەر'),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Field 2: دۆخی هەژمار
          Row(
            children: [
              Expanded(
                child: Text(
                  tx('دۆخی هەژمار'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: RC.fg(Color(0xFF475569))),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: RC.bg(Color(0xFFDCFCE7)),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle, size: 8, color: RC.fg(Color(0xFF16A34A))),
                    const SizedBox(width: 6),
                    Text(
                      tx('چالاکە'),
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: RC.fg(Color(0xFF16A34A))),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Footer info text
          Text(
            tx('هەموو تایبەتمەندییەکان دەستکەوتوون.'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: RC.fg(Color(0xFF94A3B8)), fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  // Card 4: پارەدان و کرێ (Payment & Fees)
  Widget _buildPaymentFeesCard() {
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
          // Header with Credit Card Icon
          Row(
            children: [
              Expanded(
                child: Text(
                  tx('پارەدان و کرێ'),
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
                child: Icon(Icons.credit_card_rounded, color: RC.fg(Color(0xFF334155)), size: 20),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Row 1: کرێی دلیڤەری: دینار 2500
          _buildLabeledField(
            label: 'کرێی دلیڤەری',
            field: Container(
              height: 40,
              decoration: BoxDecoration(
                color: _s._cardColor,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _s._borderColor),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: TextField(
                        controller: _s._deliveryFeeCtrl,
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.start,
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: RC.fg(Color(0xFF1E293B))),
                        decoration: const InputDecoration(border: InputBorder.none, isDense: true),
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: RC.bg(Color(0xFFF8F9FA)),
                      border: BorderDirectional(start: BorderSide(color: RC.bg(Color(0xFFE2E8F0)))),
                    ),
                    child: Text(
                      tx('دینار'),
                      style: TextStyle(fontSize: 11.5, color: RC.fg(Color(0xFF64748B)), fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Row 2: کۆمیسیۆنی فرۆشیار: % 10
          _buildLabeledField(
            label: 'کۆمیسیۆنی فرۆشیار',
            field: Container(
              height: 40,
              decoration: BoxDecoration(
                color: _s._cardColor,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _s._borderColor),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: TextField(
                        controller: _s._commissionCtrl,
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.start,
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: RC.fg(Color(0xFF1E293B))),
                        decoration: const InputDecoration(border: InputBorder.none, isDense: true),
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: RC.bg(Color(0xFFF8F9FA)),
                      border: BorderDirectional(start: BorderSide(color: RC.bg(Color(0xFFE2E8F0)))),
                    ),
                    child: Text(
                      tx('%'),
                      style: TextStyle(fontSize: 13, color: RC.fg(Color(0xFF64748B)), fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Save Button: پاشەکەوتکردن
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: RC.bg(Color(0xFFEA580C)),
              foregroundColor: RC.fg(Colors.white),
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => _s._saveDeliveryAndPlatformSettings('ڕێکخستنەکانی پارەدان و کرێ نوێکرانەوە'),
            child: Text(tx('پاشەکەوتکردن'), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }

  // Card 5: ئاگادارکردنەوەکان (Notifications Settings)
  Widget _buildNotificationsSettingsCard() {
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
          // Header with Notification Bell Icon
          Row(
            children: [
              Expanded(
                child: Text(
                  tx('ئاگادارکردنەوەکان'),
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
                  color: RC.bg(Color(0xFFDCFCE7)),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.notifications_active_rounded, color: RC.fg(Color(0xFF16A34A)), size: 20),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Switch 1: داواکاریی نوێ
          _buildToggleRow(
            label: tx('داواکاریی نوێ'),
            value: _s._notifyNewOrder,
            onChanged: (v) => setState(() => _s._notifyNewOrder = v),
          ),
          const SizedBox(height: 8),

          // Switch 2: گۆڕانی دۆخی دلیڤەری
          _buildToggleRow(
            label: tx('گۆڕانی دۆخی دلیڤەری'),
            value: _s._notifyDeliveryStatus,
            onChanged: (v) => setState(() => _s._notifyDeliveryStatus = v),
          ),
          const SizedBox(height: 8),

          // Switch 3: تۆمارکردنی فرۆشیاری نوێ
          _buildToggleRow(
            label: tx('تۆمارکردنی فرۆشیاری نوێ'),
            value: _s._notifyNewVendor,
            onChanged: (v) => setState(() => _s._notifyNewVendor = v),
          ),
        ],
      ),
    );
  }

  Widget _buildToggleRow({
    required String label,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(
            tx(label),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: RC.fg(Color(0xFF334155))),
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
    );
  }

  Widget _buildLabeledField({
    required String label,
    required Widget field,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 380) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                tx(label),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: RC.fg(Color(0xFF475569))),
              ),
              const SizedBox(height: 6),
              field,
            ],
          );
        }
        return Row(
          children: [
            SizedBox(
              width: 110,
              child: Text(
                tx(label),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: RC.fg(Color(0xFF475569))),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(child: field),
          ],
        );
      },
    );
  }

  Widget _buildSettingsInputField({
    required String label,
    required TextEditingController controller,
    bool isPhone = false,
  }) {
    return _buildLabeledField(
      label: label,
      field: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: _s._cardColor,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _s._borderColor),
        ),
        child: Directionality(
          // Phone must be LTR + left-aligned or digits look reversed (e.g. 0000 000 0750).
          textDirection: isPhone ? TextDirection.ltr : (widget.lang == 'en' ? TextDirection.ltr : TextDirection.rtl),
          child: TextField(
            controller: controller,
            keyboardType: isPhone ? TextInputType.phone : TextInputType.text,
            textAlign: isPhone ? TextAlign.left : TextAlign.start,
            inputFormatters: isPhone
                ? <TextInputFormatter>[IraqPhoneFormatter()]
                : const <TextInputFormatter>[],
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: RC.fg(Color(0xFF334155))),
            decoration: InputDecoration(
              border: InputBorder.none,
              isDense: true,
              hintText: txn(isPhone ? '0750 000 0000' : null),
              hintStyle: TextStyle(fontSize: 12.5, color: RC.fg(Color(0xFF94A3B8))),
            ),
          ),
        ),
      ),
    );
  }
}
