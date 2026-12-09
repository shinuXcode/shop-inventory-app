import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:sbill/core/database/app_database.dart';

void main() {
  test('dashboard sales and top sellers exclude cancelled sales and subtract returns', () async {
    final db = AppDatabase.forTesting();
    addTearDown(db.close);
    final now = DateTime.now();
    await db.saveItem(ItemsCompanion.insert(
      id: 'dashboard-item',
      name: 'Test Product',
      priceMinor: 10000,
      taxRate: const Value(0),
      costMinor: const Value(4000),
      stockQuantity: const Value(10),
      createdAt: now,
      updatedAt: now,
    ));
    final item = (await db.select(db.items).getSingle());

    await db.checkout(
      invoiceId: 'dashboard-sale',
      invoiceNumber: 'INV-DASH-1',
      cart: [CartLine(id: 'dashboard-line', item: item, quantity: 2)],
      discountMinor: 0,
      paymentMethod: 'cash',
    );
    await db.checkout(
      invoiceId: 'dashboard-cancelled',
      invoiceNumber: 'INV-DASH-2',
      cart: [CartLine(id: 'dashboard-line-cancelled', item: item, quantity: 1)],
      discountMinor: 0,
      paymentMethod: 'cash',
    );
    await (db.update(db.invoices)
          ..where((row) => row.id.equals('dashboard-cancelled')))
        .write(const InvoicesCompanion(status: Value('cancelled')));

    await db.recordSalesReturn(
      id: 'dashboard-return',
      returnNumber: 'RET-DASH-1',
      invoiceId: 'dashboard-sale',
      lines: const [SalesReturnLine(invoiceItemId: 'dashboard-line', quantity: 1)],
      refundMethod: 'cash',
      restock: true,
    );

    expect(await db.todaySalesMinor(), 10000);
    expect(await db.todayInvoiceCount(), 1);
    final top = await db.topSellingItems();
    expect(top, hasLength(1));
    expect(top.single.name, 'Test Product');
    expect(top.single.quantity, 1);
    expect(top.single.totalMinor, 10000);
  });
}
