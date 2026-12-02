import 'dart:typed_data';
import 'dart:ui' as ui;

class ShopStatementPair {
  final String label;
  final String value;

  const ShopStatementPair(this.label, this.value);
}

class ShopStatementTable {
  final String title;
  final String emptyText;
  final List<String> headers;
  final List<List<String>> rows;

  /// Column indexes whose text should stay left-to-right (amounts, dates).
  final Set<int> ltrColumns;

  const ShopStatementTable({
    required this.title,
    required this.emptyText,
    required this.headers,
    required this.rows,
    this.ltrColumns = const {},
  });
}

class ShopStatementPrintData {
  final bool rtl;
  final String langCode;
  final String brandName;
  final String shopName;
  final String periodLine;
  final String printedLine;
  final String todayTitle;
  final String todayAmount;
  final String todayMeta;
  final String example;
  final List<ShopStatementPair> chips;
  final List<ShopStatementTable> tables;

  const ShopStatementPrintData({
    required this.rtl,
    required this.langCode,
    required this.brandName,
    required this.shopName,
    required this.periodLine,
    required this.printedLine,
    required this.todayTitle,
    required this.todayAmount,
    required this.todayMeta,
    required this.example,
    required this.chips,
    required this.tables,
  });
}

/// The logo file is a large canvas. The colored mark sits in one corner and
/// the rest is transparent or solid black, which would print as a black block.
/// Keep only the colored mark so the header stays the yellow app logo.
Future<Uint8List> cropLogoMark(Uint8List bytes) async {
  ui.Codec? codec;
  ui.Image? image;
  ui.Image? cropped;
  try {
    codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    image = frame.image;
    final raw = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (raw == null) return bytes;
    final pixels = raw.buffer.asUint8List();
    final w = image.width;
    final h = image.height;
    var minX = w;
    var minY = h;
    var maxX = 0;
    var maxY = 0;
    var found = false;
    for (var y = 0; y < h; y++) {
      final row = y * w * 4;
      for (var x = 0; x < w; x++) {
        final i = row + x * 4;
        final r = pixels[i];
        final g = pixels[i + 1];
        final b = pixels[i + 2];
        final a = pixels[i + 3];
        if (a > 30 && (r > 35 || g > 35 || b > 35)) {
          found = true;
          if (x < minX) minX = x;
          if (y < minY) minY = y;
          if (x > maxX) maxX = x;
          if (y > maxY) maxY = y;
        }
      }
    }
    if (!found) return bytes;
    const pad = 20;
    minX = (minX - pad).clamp(0, w - 1);
    minY = (minY - pad).clamp(0, h - 1);
    maxX = (maxX + pad).clamp(0, w - 1);
    maxY = (maxY + pad).clamp(0, h - 1);
    final cw = maxX - minX + 1;
    final ch = maxY - minY + 1;
    if (cw < 8 || ch < 8) return bytes;

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawImageRect(
      image,
      ui.Rect.fromLTWH(minX.toDouble(), minY.toDouble(), cw.toDouble(), ch.toDouble()),
      ui.Rect.fromLTWH(0, 0, cw.toDouble(), ch.toDouble()),
      ui.Paint(),
    );
    final picture = recorder.endRecording();
    cropped = await picture.toImage(cw, ch);
    picture.dispose();
    final png = await cropped.toByteData(format: ui.ImageByteFormat.png);
    if (png == null) return bytes;
    return png.buffer.asUint8List();
  } catch (_) {
    return bytes;
  } finally {
    image?.dispose();
    cropped?.dispose();
    codec?.dispose();
  }
}

String buildShopStatementHtml(
  ShopStatementPrintData data, {
  String logoBase64 = '',
  String fontBase64 = '',
}) {
  final dir = data.rtl ? 'rtl' : 'ltr';
  final lang = data.langCode == 'ku' ? 'ckb' : data.langCode;
  final fontFace = fontBase64.isEmpty
      ? ''
      : '''
@font-face {
  font-family: "NotoKufiArabic";
  src: url("data:font/ttf;base64,$fontBase64") format("truetype");
  font-weight: 400;
  font-style: normal;
  font-display: block;
}''';
  final brand = _esc(data.brandName);
  final logo = logoBase64.isEmpty
      ? ''
      : '<img class="logo" alt="$brand" src="data:image/png;base64,$logoBase64" />';
  final chips = data.chips
      .map(
        (c) =>
            '<div class="chip"><div class="k">${_esc(c.label)}</div><div class="v" dir="ltr">${_esc(c.value)}</div></div>',
      )
      .join();
  final tables = data.tables.map(_tableHtml).join();

  return '''
<!DOCTYPE html>
<html lang="$lang" dir="$dir">
<head>
<meta charset="utf-8" />
<title>$brand — ${_esc(data.shopName)}</title>
<style>
  $fontFace
  @page { size: A4; margin: 14mm; }
  * { box-sizing: border-box; }
  body {
    margin: 0;
    padding: 8px 4px 24px;
    color: #0f172a;
    font-family: "NotoKufiArabic", "Segoe UI", Tahoma, Arial, sans-serif;
    background: #ffffff;
  }
  .logo { display: block; height: 64px; width: auto; max-width: 200px; margin: 0 auto 6px; object-fit: contain; }
  .brand {
    margin: 0;
    text-align: center;
    color: #EA580C;
    font-size: 18px;
    font-weight: 800;
    letter-spacing: 1.6px;
  }
  html[dir="rtl"] .brand { letter-spacing: 0; }
  .rule { height: 3px; width: 72px; margin: 10px auto 14px; border-radius: 99px; background: #EA580C; }
  h1 { margin: 0; text-align: center; font-size: 22px; font-weight: 900; }
  .sub { margin: 6px 0 16px; text-align: center; color: #64748b; font-size: 12px; font-weight: 600; }
  .due {
    background: #ecfdf5;
    border: 1px solid #86efac;
    border-radius: 14px;
    padding: 14px 16px;
  }
  .due .label { font-size: 13px; font-weight: 800; }
  .due .amount { margin-top: 4px; font-size: 28px; font-weight: 900; color: #166534; }
  .due .meta { margin: 8px 0 0; font-size: 12px; font-weight: 600; }
  .due .example { margin: 6px 0 0; font-size: 11.5px; color: #3f3f46; font-weight: 600; }
  .chips { display: flex; flex-wrap: wrap; gap: 8px; margin: 14px 0 6px; }
  .chip {
    border: 1px solid #e2e8f0;
    background: #f8fafc;
    border-radius: 12px;
    padding: 8px 12px;
    min-width: 120px;
  }
  .chip .k { font-size: 11px; font-weight: 700; color: #64748b; }
  .chip .v { font-size: 14px; font-weight: 900; margin-top: 2px; }
  h2 { margin: 18px 0 6px; font-size: 14px; font-weight: 900; }
  table { width: 100%; border-collapse: collapse; }
  th, td {
    border-bottom: 1px solid #e2e8f0;
    padding: 7px 8px;
    font-size: 12px;
    text-align: start;
    vertical-align: top;
  }
  th { font-size: 11px; color: #475569; font-weight: 800; }
  td.num, th.num { white-space: nowrap; }
  .empty { color: #64748b; font-weight: 600; }
  tr, .chip, .due { break-inside: avoid; }
  h2 { break-after: avoid; }
  @media print {
    body { -webkit-print-color-adjust: exact; print-color-adjust: exact; }
  }
</style>
</head>
<body>
  $logo
  <p class="brand">$brand</p>
  <div class="rule"></div>
  <h1>${_esc(data.shopName)}</h1>
  <p class="sub">${_esc(data.periodLine)} · ${_esc(data.printedLine)}</p>
  <section class="due">
    <div class="label">${_esc(data.todayTitle)}</div>
    <div class="amount" dir="ltr">${_esc(data.todayAmount)}</div>
    <p class="meta" dir="auto">${_esc(data.todayMeta)}</p>
    <p class="example" dir="auto">${_esc(data.example)}</p>
  </section>
  <div class="chips">$chips</div>
  $tables
  <script>
    window.onload = async function () {
      try {
        if (document.fonts && document.fonts.ready) await document.fonts.ready;
      } catch (e) {}
      setTimeout(function () { window.print(); }, 120);
    };
    window.onafterprint = function () {
      try { parent.postMessage('rega-shop-print-done', '*'); } catch (e) {}
    };
  </script>
</body>
</html>
''';
}

String _tableHtml(ShopStatementTable table) {
  final heads = table.headers.asMap().entries.map((e) {
    final cls = table.ltrColumns.contains(e.key) ? ' class="num"' : '';
    final dir = table.ltrColumns.contains(e.key) ? ' dir="ltr"' : '';
    return '<th$cls$dir>${_esc(e.value)}</th>';
  }).join();
  final body = table.rows.isEmpty
      ? '<tr><td class="empty" colspan="${table.headers.length}">${_esc(table.emptyText)}</td></tr>'
      : table.rows.map((row) {
          final cells = row.asMap().entries.map((e) {
            final ltr = table.ltrColumns.contains(e.key);
            final cls = ltr ? ' class="num"' : '';
            final dir = ltr ? ' dir="ltr"' : '';
            return '<td$cls$dir>${_esc(e.value)}</td>';
          }).join();
          return '<tr>$cells</tr>';
        }).join();
  return '''
<section>
  <h2>${_esc(table.title)}</h2>
  <table>
    <thead><tr>$heads</tr></thead>
    <tbody>$body</tbody>
  </table>
</section>''';
}

String _esc(String input) {
  return input
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&#39;');
}
