/// Stock of one item at one branch plant, from ORCH_55_BRANCH_STOCK_CHECK.
class BranchStock {
  final num available;
  final String location;
  final String lot;
  final String branchPlant;

  const BranchStock({
    required this.available,
    required this.location,
    required this.lot,
    required this.branchPlant,
  });
}

/// Why a stock check gave no stock.
enum BranchStockError {
  /// JDE error 0267 "Item Number Invalid": the item is not in the Item
  /// Master (P4101).
  itemNotFound,

  /// Any other JDE answer, or no answer.
  failed,
}

/// Answer of ORCH_55_BRANCH_STOCK_CHECK: the [stock], or why there is none.
class BranchStockResult {
  final BranchStock? stock;
  final BranchStockError? error;

  const BranchStockResult.stock(BranchStock this.stock) : error = null;

  const BranchStockResult.error(BranchStockError this.error) : stock = null;
}
