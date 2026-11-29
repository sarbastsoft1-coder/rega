import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../rega_colors.dart';
import '../rega_i18n.dart';

/// One-time reveal of a backend-generated account password.
Future<void> showTemporaryPasswordDialog(
  BuildContext context, {
  required String title,
  required String password,
  String? accountLabel,
}) async {
  if (password.isEmpty) return;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) {
      return Directionality(
        textDirection: RegaI18n.lang == 'en' ? TextDirection.ltr : TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: RC.bg(Colors.white),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(
            tx(title),
            style: TextStyle(
              fontWeight: FontWeight.w900,
              color: RC.fg(const Color(0xFF111827)),
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tx('ئەم وشەی نهێنییە تەنها یەکجار پیشان دەدرێت. کۆپی بکە و بینێرە بۆ خاوەن هەژمار.'),
                style: TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: RC.fg(const Color(0xFF4B5563)),
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (accountLabel != null && accountLabel.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  accountLabel,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: RC.fg(const Color(0xFF1F2937)),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: RC.bg(const Color(0xFFF3F4F6)),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: RC.bg(const Color(0xFFE5E7EB))),
                ),
                child: SelectableText(
                  password,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.6,
                    color: RC.fg(const Color(0xFF111827)),
                    fontFamily: 'Consolas',
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: password));
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(
                      content: Text(tx('وشەی نهێنی کۆپی کرا')),
                      backgroundColor: RC.bg(const Color(0xFF16A34A)),
                      duration: const Duration(seconds: 2),
                    ),
                  );
                }
              },
              child: Text(tx('کۆپیکردن')),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: RC.bg(const Color(0xFF113E2E)),
                foregroundColor: RC.fg(Colors.white),
              ),
              onPressed: () => Navigator.pop(ctx),
              child: Text(tx('باشە')),
            ),
          ],
        ),
      );
    },
  );
}
