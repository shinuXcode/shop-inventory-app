import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:sbill/core/database/app_database.dart';
import 'package:sbill/core/billing/indian_gst.dart';
import 'package:sbill/core/billing/checkout_payment_allocation.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting();
  });

  tearDown(() async {
    await db.close();
  });

  Future<Item> seedItem({int stock = 10}) async {
    final now = DateTime(2026);
    await db.saveItem(ItemsCompanion.insert(
      id: 'item-1',
      sku: const Value('USB001'),
      name: 'USB Cable',
      priceMinor: 19900,
      taxRate: const Value(18),
      stockQuantity: Value(stock),
      lowStockThreshold: const Value(2),
      createdAt: now,
      updatedAt: now,
    ));
    return (await db.select(db.items).getSingle());
  }

  test('checkout creates one invoice, item and reduces stock atomically', () async {
    final item = await seedItem();
    await db.checkout(
      invoiceId: 'invoice-1',
      invoiceNumber: 'INV-1',
      cart: [CartLine(id: 'line-1', item: item, quantity: 2)],
      discountMinor: 0,
      paymentMethod: 'cash',
    );

    expect((await db.select(db.invoices).get()).length, 1);
    expect((await db.select(db.invoiceItems).get()).length, 1);
    expect((await db.select(db.items).getSingle()).stockQuantity, 8);
    expect((await db.select(db.syncQueue).get()).length, 3);
  });

  test('checkout applies customer, discount and payment method to stored invoice', () async {
    final item = await seedItem();
    final now = DateTime(2026);
    await db.saveCustomer(CustomersCompanion.insert(
      id: 'customer-1',
      name: 'Checkout Customer',
      createdAt: now,
      updatedAt: now,
    ));
    await db.checkout(
      invoiceId: 'invoice-discount',
      invoiceNumber: 'INV-DISCOUNT',
      customerId: 'customer-1',
      cart: [CartLine(id: 'line-discount', item: item, quantity: 2)],
      discountMinor: 1000,
      paymentMethod: 'upi',
    );
    final invoice = await db.invoiceById('invoice-discount');
    expect(invoice, isNotNull);
    expect(invoice!.customerId, 'customer-1');
    expect(invoice.discountMinor, 1000);
    expect(invoice.taxMinor, 6984);
    expect(invoice.cgstMinor, 3492);
    expect(invoice.sgstMinor, 3492);
    expect(invoice.igstMinor, 0);
    expect(invoice.gstSupplyType, 'intraState');
    expect(invoice.totalMinor, 45784);
    expect(invoice.paymentMethod, 'upi');
    expect(invoice.paidMinor, invoice.totalMinor);
    expect(invoice.paymentStatus, 'paid');
    expect(await db.customerPaymentsFor('customer-1'), hasLength(1));
    final gst = await db.gstSummaryBetween(DateTime(2026), DateTime(2027));
    expect(gst.cgstMinor, 3492);
    expect(gst.sgstMinor, 3492);
    expect(gst.igstMinor, 0);
    expect(gst.totalMinor, 6984);
    expect((await db.select(db.syncQueue).get()).length, 5);
  });

  test('insufficient stock rolls back invoice and stock changes', () async {
    final item = await seedItem(stock: 2);

    expect(
      () => db.checkout(
        invoiceId: 'invoice-fail',
        invoiceNumber: 'INV-FAIL',
        cart: [CartLine(id: 'line-fail', item: item, quantity: 3)],
        discountMinor: 0,
        paymentMethod: 'cash',
      ),
      throwsStateError,
    );

    expect((await db.select(db.invoices).get()), isEmpty);
    expect((await db.select(db.invoiceItems).get()), isEmpty);
    expect((await db.select(db.items).getSingle()).stockQuantity, 2);
    expect((await db.select(db.syncQueue).get()).length, 1);
  });

  test('stale cart cannot oversell stock after another checkout', () async {
    final staleItem = await seedItem(stock: 10);

    await db.checkout(
      invoiceId: 'invoice-first',
      invoiceNumber: 'INV-FIRST',
      cart: [CartLine(id: 'line-first', item: staleItem, quantity: 7)],
      discountMinor: 0,
      paymentMethod: 'cash',
    );

    await expectLater(
      db.checkout(
        invoiceId: 'invoice-second',
        invoiceNumber: 'INV-SECOND',
        cart: [CartLine(id: 'line-second', item: staleItem, quantity: 7)],
        discountMinor: 0,
        paymentMethod: 'cash',
      ),
      throwsStateError,
    );

    expect((await db.select(db.items).getSingle()).stockQuantity, 3);
    expect((await db.select(db.invoices).get()).length, 1);
  });

  test('concurrent checkouts cannot sell the same final unit twice', () async {
    final item = await seedItem(stock: 1);

    Future<bool> attempt(String suffix) async {
      try {
        await db.checkout(
          invoiceId: 'invoice-$suffix',
          invoiceNumber: 'INV-$suffix',
          cart: [CartLine(id: 'line-$suffix', item: item, quantity: 1)],
          discountMinor: 0,
          paymentMethod: 'cash',
        );
        return true;
      } on StateError {
        return false;
      }
    }

    final outcomes = await Future.wait([attempt('a'), attempt('b')]);
    expect(outcomes.where((success) => success), hasLength(1));
    expect((await db.select(db.items).getSingle()).stockQuantity, 0);
    expect((await db.select(db.invoices).get()).length, 1);
  });

  test('inter-state checkout stores IGST instead of CGST and SGST', () async {
    final item = await seedItem();
    await db.checkout(
      invoiceId: 'invoice-interstate',
      invoiceNumber: 'INV-INTERSTATE',
      cart: [CartLine(id: 'line-interstate', item: item, quantity: 1)],
      discountMinor: 0,
      paymentMethod: 'upi',
      gstSupplyType: GstSupplyType.interState,
    );

    final invoice = await db.invoiceById('invoice-interstate');
    expect(invoice, isNotNull);
    expect(invoice!.gstSupplyType, 'interState');
    expect(invoice.cgstMinor, 0);
    expect(invoice.sgstMinor, 0);
    expect(invoice.igstMinor, 3582);
    final line = (await db.invoiceItemsFor(invoice.id)).single;
    expect(line.igstMinor, 3582);
    expect(line.cgstMinor, 0);
    expect(line.sgstMinor, 0);
  });

  test('checkout rejects a stale cart after product price or GST changes', () async {
    final staleItem = await seedItem();
    await (db.update(db.items)..where((table) => table.id.equals(staleItem.id)))
        .write(const ItemsCompanion(priceMinor: Value(21000)));

    await expectLater(
      db.checkout(
        invoiceId: 'invoice-stale-price',
        invoiceNumber: 'INV-STALE-PRICE',
        cart: [CartLine(id: 'line-stale-price', item: staleItem, quantity: 1)],
        discountMinor: 0,
        paymentMethod: 'cash',
      ),
      throwsStateError,
    );
    expect(await db.select(db.invoices).get(), isEmpty);
    expect((await db.select(db.items).getSingle()).stockQuantity, 10);
  });
  test('checkout records multiple payment allocations and partial balance', () async {
    final item = await seedItem();
    final now = DateTime(2026);
    await db.saveCustomer(CustomersCompanion.insert(
      id: 'customer-split',
      name: 'Split Payment Customer',
      createdAt: now,
      updatedAt: now,
    ));

    await db.checkout(
      invoiceId: 'invoice-split',
      invoiceNumber: 'INV-SPLIT',
      customerId: 'customer-split',
      cart: [CartLine(id: 'line-split', item: item, quantity: 2)],
      discountMinor: 0,
      paymentMethod: 'split',
      paymentAllocations: const [
        CheckoutPaymentAllocation(paymentMethod: 'cash', amountMinor: 10000),
        CheckoutPaymentAllocation(paymentMethod: 'upi', amountMinor: 20000, reference: 'UPI-REF-1'),
      ],
      notes: 'Cash tendered ₹100; change ₹0',
    );

    final invoice = (await db.invoiceById('invoice-split'))!;
    expect(invoice.paymentMethod, 'split');
    expect(invoice.paidMinor, 30000);
    expect(invoice.paymentStatus, 'partial');
    expect(invoice.notes, 'Cash tendered ₹100; change ₹0');

    final receipts = await db.customerPaymentsFor('customer-split');
    expect(receipts, hasLength(2));
    expect(receipts.map((row) => row.paymentMethod).toSet(), {'cash', 'upi'});
    expect(receipts.fold<int>(0, (sum, row) => sum + row.amountMinor), 30000);
    expect(receipts.singleWhere((row) => row.paymentMethod == 'upi').reference, 'UPI-REF-1');
  });

}
