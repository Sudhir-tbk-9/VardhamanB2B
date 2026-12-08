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
