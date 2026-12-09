/// One tender line in a checkout. Amounts are the amount applied to the invoice,
/// not the physical cash handed over (cash change is calculated separately).
class CheckoutPaymentAllocation {
  const CheckoutPaymentAllocation({
    required this.paymentMethod,
    required this.amountMinor,
    this.reference,
  });

  final String paymentMethod;
  final int amountMinor;
  final String? reference;
}
