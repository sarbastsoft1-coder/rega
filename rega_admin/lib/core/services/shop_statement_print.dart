import 'shop_statement_document.dart';
import 'shop_statement_print_io.dart'
    if (dart.library.html) 'shop_statement_print_web.dart' as impl;

export 'shop_statement_document.dart';

Future<void> printShopStatement(ShopStatementPrintData data) {
  return impl.printShopStatement(data);
}
