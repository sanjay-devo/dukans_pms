typedef Rec = Map<String, Object?>;

class Perm {
  static const viewProducts = 'view_products',
      editProducts = 'edit_products',
      viewStock = 'view_stock',
      adjustStock = 'adjust_stock',
      createSales = 'create_sales',
      discounts = 'discounts',
      viewSales = 'view_sales',
      refunds = 'refunds',
      customers = 'customers',
      purchases = 'purchases',
      print = 'print',
      reports = 'reports',
      staff = 'staff';
  static const all = [viewProducts, editProducts, viewStock, adjustStock, createSales, discounts, viewSales, refunds, customers, purchases, print, reports, staff];
  static const labels = {
    viewProducts: 'View products',
    editProducts: 'Add / edit products',
    viewStock: 'View stock',
    adjustStock: 'Adjust stock',
    createSales: 'Create sales',
    discounts: 'Apply discounts',
    viewSales: 'View sales history',
    refunds: 'Process refunds',
    customers: 'Manage customers',
    purchases: 'Purchases & restock',
    print: 'Print receipts',
    reports: 'View reports',
    staff: 'Manage other staff',
  };
  static const staffDefault = [viewProducts, viewStock, createSales, viewSales, customers, print];
}

class PermissionDenied implements Exception {
  final String perm;
  PermissionDenied(this.perm);
  @override
  String toString() => 'You do not have permission: ${Perm.labels[perm] ?? perm}. Ask the shop owner.';
}

class AppError implements Exception {
  final String message;
  AppError(this.message);
  @override
  String toString() => message;
}

/// Signed-in user + active shop membership. Every repository call checks it.
class Session {
  final Rec user;
  final Rec shop;
  final Rec member;
  Session(this.user, this.shop, this.member);

  String get userId => user['id'] as String;
  String get userName => user['name'] as String;
  String get shopId => shop['id'] as String;
  bool get isOwner => member['role'] == 'owner';
  Set<String> get perms => isOwner ? Perm.all.toSet() : (member['permissions'] as String? ?? '').split(',').where((e) => e.isNotEmpty).toSet();
  bool can(String p) => perms.contains(p);
  void require(String p) {
    if (!can(p)) throw PermissionDenied(p);
  }

  void requireOwner() {
    if (!isOwner) throw AppError('Only the shop owner can do this.');
  }

  bool flag(String k) => (shop[k] as int? ?? 0) == 1;
  int intOf(String k) => shop[k] as int? ?? 0;
}
