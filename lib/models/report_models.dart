class TrialBalanceRow {
  final int accountId;
  final String code;
  final String name;
  final String type;
  final double totalDebit;
  final double totalCredit;

  const TrialBalanceRow({
    required this.accountId,
    required this.code,
    required this.name,
    required this.type,
    required this.totalDebit,
    required this.totalCredit,
  });

  double get netDebit => totalDebit > totalCredit ? totalDebit - totalCredit : 0;
  double get netCredit => totalCredit > totalDebit ? totalCredit - totalDebit : 0;
}

class StatementRow {
  final String date;
  final String entryNumber;
  final String description;
  final double debit;
  final double credit;
  final double runningBalance;

  const StatementRow({
    required this.date,
    required this.entryNumber,
    required this.description,
    required this.debit,
    required this.credit,
    required this.runningBalance,
  });
}

class FinancialSummary {
  final double totalSales;
  final double totalSalesReturns;
  final double otherRevenue;
  final double totalPurchases;
  final double totalPurchaseReturns;
  final double totalExpenses;
  final double vatOutput;
  final double vatInput;
  final double cashAndBankBalance;
  final double receivablesBalance;
  final double payablesBalance;
  final double inventoryValue;
  final int lowStockCount;
  final List<TrialBalanceRow> trialBalance;

  const FinancialSummary({
    required this.totalSales,
    required this.totalSalesReturns,
    required this.otherRevenue,
    required this.totalPurchases,
    required this.totalPurchaseReturns,
    required this.totalExpenses,
    required this.vatOutput,
    required this.vatInput,
    required this.cashAndBankBalance,
    required this.receivablesBalance,
    required this.payablesBalance,
    required this.inventoryValue,
    required this.lowStockCount,
    required this.trialBalance,
  });

  double get netSales => totalSales - totalSalesReturns;
  double get netPurchases => totalPurchases - totalPurchaseReturns;
  double get totalRevenue => netSales + otherRevenue;
  double get grossProfit => netSales - netPurchases;
  double get netProfit => totalRevenue - netPurchases - totalExpenses;
  double get netVatPayable => vatOutput - vatInput;
}
