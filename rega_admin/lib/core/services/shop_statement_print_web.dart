import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:flutter/services.dart';
import 'package:web/web.dart' as web;

import 'shop_statement_document.dart';

Future<void> printShopStatement(ShopStatementPrintData data) async {
  final logoBytes = await rootBundle.load('assets/logo2.png');
  final logo = await cropLogoMark(logoBytes.buffer.asUint8List());
  String fontBase64 = '';
  try {
    final font = await rootBundle.load('assets/fonts/NotoKufiArabic.ttf');
    fontBase64 = base64Encode(font.buffer.asUint8List());
  } catch (_) {}

  final htmlText = buildShopStatementHtml(
    data,
    logoBase64: base64Encode(logo),
    fontBase64: fontBase64,
  );
  final blob = web.Blob(
    [htmlText.toJS].toJS,
    web.BlobPropertyBag(type: 'text/html;charset=utf-8'),
  );
  final url = web.URL.createObjectURL(blob);
  final iframe = web.HTMLIFrameElement()
    ..style.position = 'fixed'
    ..style.left = '0'
    ..style.top = '0'
    ..style.width = '100%'
    ..style.height = '100%'
    ..style.border = '0'
    ..style.backgroundColor = 'white'
    ..style.zIndex = '2147483646';

  final body = web.document.body;
  if (body == null) {
    web.URL.revokeObjectURL(url);
    throw StateError('print document unavailable');
  }

  var cleaned = false;
  JSFunction? listener;

  void cleanup() {
    if (cleaned) return;
    cleaned = true;
    final current = listener;
    if (current != null) web.window.removeEventListener('message', current);
    iframe.remove();
    web.URL.revokeObjectURL(url);
  }

  final messageListener = (web.Event event) {
    final data = (event as web.MessageEvent).data?.dartify();
    if (data == 'rega-shop-print-done') cleanup();
  }.toJS;
  listener = messageListener;
  web.window.addEventListener('message', messageListener);

  final loaded = Completer<void>();
  iframe.addEventListener(
    'load',
    (web.Event _) {
      if (!loaded.isCompleted) loaded.complete();
    }.toJS,
  );
  body.append(iframe);
  iframe.src = url;
  try {
    await loaded.future.timeout(const Duration(seconds: 12));
  } catch (_) {
    cleanup();
    rethrow;
  }
  // If the browser never fires afterprint, drop the page so the app is usable again.
  unawaited(Future<void>.delayed(const Duration(seconds: 90), cleanup));
}
