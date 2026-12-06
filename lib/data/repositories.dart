import 'package:sqflite/sqflite.dart';
import '../core/money.dart';
import 'session.dart';

Future<void> audit(DatabaseExecutor t, Session s, String action, String detail) => t.insert('audit_log',
    {'id': newId(), 'shop_id': s.shopId, 'actor': s.userName, 'action': action, 'detail': detail, 'created_at': nowMs()});

const defaultUnits = [
  ['pcs', 'Pieces', 0], ['kg', 'Kilogram', 3], ['g', 'Gram', 0], ['l', 'Litre', 3],
  ['ml', 'Millilitre', 0], ['pkt', 'Packet', 0], ['box', 'Box', 0], ['dozen', 'Dozen', 0],
];

class ShopRepository {
  final Database db;
  ShopRepository(this.db);

  Future<Rec> createShop(Rec user, Rec data) async {
    final id = newId();
    await db.transaction((t) async {
      await t.insert('shops', {...data, 'id': id, 'owner_user_id': user['id'], 'created_at': nowMs()});
      await t.insert('members', {'id': newId(), 'shop_id': id, 'user_id': user['id'], 'role': 'owner', 'permissions': Perm.all.join(','), 'active': 1, 'last_active': nowMs()});
      for (final u in defaultUnits) {
        await t.insert('units', {'id': newId(), 'shop_id': id, 'code': u[0], 'name': u[1], 'decimals': u[2]});
      }
    });
    return (await db.query('shops', where: 'id = ?', whereArgs: [id])).first;
  }

  Future<Rec> update(Session s, Rec data) async {
    s.requireOwner();
    data.remove('id');
    data.remove('owner_user_id');
    await db.transaction((t) async {
      await t.update('shops', data, where: 'id = ?', whereArgs: [s.shopId]);
      await audit(t, s, 'shop_update', data.keys.join(','));
    });
    return (await db.query('shops', where: 'id = ?', whereArgs: [s.shopId])).first;
  }

  Future<Rec?> shop(String id) async {
    final r = await db.query('shops', where: 'id = ?', whereArgs: [id]);
    return r.isEmpty ? null : r.first;
  }
}

class CatalogRepository {
  final Database db;
  CatalogRepository(this.db);

  // ---- units & categories
  Future<List<Rec>> units(Session s) => db.query('units', where: 'shop_id = ?', whereArgs: [s.shopId], orderBy: 'code');
  Future<Map<String, int>> unitDecimals(Session s) async => {for (final u in await units(s)) u['code'] as String: u['decimals'] as int};
  Future<void> saveUnit(Session s, String code, String name, int decimals) async {
    s.require(Perm.editProducts);
    if (code.trim().isEmpty) throw AppError('Unit code required');
    await db.insert('units', {'id': newId(), 'shop_id': s.shopId, 'code': code.trim().toLowerCase(), 'name': name.trim(), 'decimals': decimals.clamp(0, 3)},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<Rec>> categories(Session s, {bool archived = false}) =>
      db.query('categories', where: 'shop_id = ? AND archived = ?', whereArgs: [s.shopId, archived ? 1 : 0], orderBy: 'sort, name');
  Future<void> saveCategory(Session s, {String? id, required String name}) async {
    s.require(Perm.editProducts);
    if (name.trim().isEmpty) throw AppError('Name required');
    if (id == null) {
      final c = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM categories WHERE shop_id = ?', [s.shopId])) ?? 0;
      await db.insert('categories', {'id': newId(), 'shop_id': s.shopId, 'name': name.trim(), 'sort': c});
    } else {
      await db.update('categories', {'name': name.trim()}, where: 'id = ? AND shop_id = ?', whereArgs: [id, s.shopId]);
    }
  }

  Future<void> reorderCategories(Session s, List<String> ids) async {
    s.require(Perm.editProducts);
    final b = db.batch();
    for (var i = 0; i < ids.length; i++) {
      b.update('categories', {'sort': i}, where: 'id = ? AND shop_id = ?', whereArgs: [ids[i], s.shopId]);
    }
    await b.commit(noResult: true);
  }

  /// Archive (never hard delete) — products keep their reference.
  Future<void> setCategoryArchived(Session s, String id, bool archived) async {
    s.require(Perm.editProducts);
    await db.update('categories', {'archived': archived ? 1 : 0}, where: 'id = ? AND shop_id = ?', whereArgs: [id, s.shopId]);
  }

  // ---- products
  Future<List<Rec>> products(Session s,
      {String q = '', String? categoryId, String stock = 'all', String sort = 'name', bool archived = false, String? supplierId, int limit = 500}) {
    s.require(Perm.viewProducts);
    final where = <String>['p.shop_id = ?', 'p.archived = ?'];
    final args = <Object?>[s.shopId, archived ? 1 : 0];
    if (q.trim().isNotEmpty) {
      where.add('(p.name LIKE ? OR p.sku LIKE ? OR p.barcode = ? OR p.brand LIKE ?)');
      final like = '%${q.trim()}%';
      args.addAll([like, like, q.trim(), like]);
    }
    if (categoryId != null) {
      where.add('p.category_id = ?');
      args.add(categoryId);
    }
    if (supplierId != null) {
      where.add('p.supplier_id = ?');
      args.add(supplierId);
    }
    if (stock == 'low') where.add('p.stock_milli > 0 AND p.stock_milli <= p.low_stock_milli');
    if (stock == 'out') where.add('p.stock_milli <= 0');
    if (stock == 'in') where.add('p.stock_milli > 0');
    if (stock == 'inactive') where.add('p.active = 0');
    final order = {'name': 'p.name COLLATE NOCASE', 'recent': 'p.updated_at DESC', 'price': 'p.price_paise DESC', 'stock': 'p.stock_milli ASC'}[sort] ?? 'p.name';
    return db.rawQuery('''SELECT p.*, c.name AS category_name, COALESCE(u.decimals, 0) AS decimals FROM products p
      LEFT JOIN categories c ON c.id = p.category_id LEFT JOIN units u ON u.shop_id = p.shop_id AND u.code = p.unit
      WHERE ${where.join(' AND ')} ORDER BY $order LIMIT $limit''', args);
  }

  Future<Rec?> product(Session s, String id) async {
    final r = await db.rawQuery('''SELECT p.*, c.name AS category_name, sp.name AS supplier_name, COALESCE(u.decimals,0) AS decimals FROM products p
      LEFT JOIN categories c ON c.id = p.category_id LEFT JOIN suppliers sp ON sp.id = p.supplier_id
      LEFT JOIN units u ON u.shop_id = p.shop_id AND u.code = p.unit WHERE p.id = ? AND p.shop_id = ?''', [id, s.shopId]);
    return r.isEmpty ? null : r.first;
  }

  Future<Rec?> byBarcode(Session s, String code) async {
    final r = await db.rawQuery('''SELECT p.*, COALESCE(u.decimals,0) AS decimals FROM products p LEFT JOIN units u ON u.shop_id = p.shop_id AND u.code = p.unit
      WHERE p.shop_id = ? AND p.archived = 0 AND (p.barcode = ? OR p.sku = ?) LIMIT 1''', [s.shopId, code.trim(), code.trim()]);
    return r.isEmpty ? null : r.first;
  }

  Future<void> _checkUnique(DatabaseExecutor t, Session s, String? id, String col, String? v) async {
    if (v == null || v.trim().isEmpty) return;
    final r = await t.query('products', where: 'shop_id = ? AND $col = ? AND id <> ?', whereArgs: [s.shopId, v.trim(), id ?? '']);
    if (r.isNotEmpty) throw AppError('${col == 'sku' ? 'SKU' : 'Barcode'} "$v" is already used by ${r.first['name']}.');
  }

  /// Creates or updates a product. Opening stock only on create (recorded as a ledger event).
  Future<String> saveProduct(Session s, Rec data, {String? id, int openingStockMilli = 0}) async {
    s.require(Perm.editProducts);
    if ((data['name'] as String? ?? '').trim().isEmpty) throw AppError('Product name is required');
    if ((data['price_paise'] as int? ?? -1) < 0 || (data['cost_paise'] as int? ?? 0) < 0) throw AppError('Prices cannot be negative');
    final pid = id ?? newId();
    await db.transaction((t) async {
      await _checkUnique(t, s, id, 'sku', data['sku'] as String?);
      await _checkUnique(t, s, id, 'barcode', data['barcode'] as String?);
      if (id == null) {
        await t.insert('products', {...data, 'id': pid, 'shop_id': s.shopId, 'stock_milli': 0, 'created_at': nowMs(), 'updated_at': nowMs()});
        if (openingStockMilli != 0) {
          await StockLedger.move(t, s, pid, 'opening', openingStockMilli, reason: 'Opening stock', allowNegative: true);
        }
        await audit(t, s, 'product_create', data['name'] as String);
      } else {
        data.remove('stock_milli');
        final n = await t.update('products', {...data, 'updated_at': nowMs()}, where: 'id = ? AND shop_id = ?', whereArgs: [id, s.shopId]);
        if (n == 0) throw AppError('Product not found');
        await audit(t, s, 'product_update', data['name'] as String);
      }
    });
    return pid;
  }

  Future<void> setArchived(Session s, String id, bool archived) async {
    s.require(Perm.editProducts);
    await db.update('products', {'archived': archived ? 1 : 0, 'updated_at': nowMs()}, where: 'id = ? AND shop_id = ?', whereArgs: [id, s.shopId]);
  }

  Future<String> generateBarcode(Session s) async {
    // In-store EAN-13 using prefix 2 (restricted circulation). Unique within shop.
    for (var i = 0; i < 50; i++) {
      final body = '2${(DateTime.now().microsecondsSinceEpoch + i).toString().padLeft(11, '0').substring(0, 11)}';
      final code = '$body${ean13Check(body)}';
      final r = await db.query('products', where: 'shop_id = ? AND barcode = ?', whereArgs: [s.shopId, code]);
      if (r.isEmpty) return code;
    }
    throw AppError('Could not generate a unique barcode');
  }

  Future<List<Rec>> movements(Session s, {String? productId, int limit = 200}) {
    s.require(Perm.viewStock);
    return db.rawQuery('''SELECT m.*, p.name AS product_name, p.unit, COALESCE(u.decimals,0) AS decimals FROM stock_movements m JOIN products p ON p.id = m.product_id
      LEFT JOIN units u ON u.shop_id = p.shop_id AND u.code = p.unit
      WHERE m.shop_id = ? ${productId != null ? 'AND m.product_id = ?' : ''} ORDER BY m.created_at DESC LIMIT $limit''',
        [s.shopId, if (productId != null) productId]);
  }

  Future<void> adjustStock(Session s, String productId, int changeMilli, String type, String reason) async {
    s.require(Perm.adjustStock);
    if (changeMilli == 0) throw AppError('Enter a quantity');
    if (reason.trim().isEmpty) throw AppError('Reason is required');
    await db.transaction((t) async {
      await StockLedger.move(t, s, productId, type, changeMilli, reason: reason, allowNegative: s.flag('allow_negative_stock'));
      await audit(t, s, 'stock_adjust', '$productId $changeMilli $reason');
    });
  }

  Future<({int low, int out, int value, int count})> stockSummary(Session s) async {
    final r = (await db.rawQuery('''SELECT SUM(CASE WHEN stock_milli > 0 AND stock_milli <= low_stock_milli THEN 1 ELSE 0 END) AS low,
      SUM(CASE WHEN stock_milli <= 0 THEN 1 ELSE 0 END) AS out_, SUM(CASE WHEN stock_milli > 0 THEN (cost_paise * stock_milli) / 1000 ELSE 0 END) AS value,
      COUNT(*) AS cnt FROM products WHERE shop_id = ? AND archived = 0 AND active = 1''', [s.shopId])).first;
    return (low: (r['low'] as int?) ?? 0, out: (r['out_'] as int?) ?? 0, value: (r['value'] as num?)?.toInt() ?? 0, count: (r['cnt'] as int?) ?? 0);
  }
}

/// The only place stock quantities change. Every change writes a ledger event.
class StockLedger {
  static Future<void> move(DatabaseExecutor t, Session s, String productId, String type, int change,
      {String? refId, String? reason, required bool allowNegative, String? idem}) async {
    final p = await t.query('products', columns: ['stock_milli', 'name'], where: 'id = ? AND shop_id = ?', whereArgs: [productId, s.shopId]);
    if (p.isEmpty) throw AppError('Product not found');
    final before = p.first['stock_milli'] as int;
    final after = before + change;
    if (after < 0 && !allowNegative && change < 0) {
      throw AppError('Not enough stock for ${p.first['name']} (available ${Qty.fmt(before)}).');
    }
    await t.update('products', {'stock_milli': after, 'updated_at': nowMs()}, where: 'id = ?', whereArgs: [productId]);
    await t.insert('stock_movements', {
      'id': newId(), 'shop_id': s.shopId, 'product_id': productId, 'type': type, 'change_milli': change,
      'before_milli': before, 'after_milli': after, 'ref_id': refId, 'reason': reason, 'actor': s.userName,
      'created_at': nowMs(), 'idem_key': idem ?? newId(),
    });
  }
}

class CartLine {
  final Rec product;
  int qtyMilli;
  int discountPaise;
  CartLine(this.product, this.qtyMilli, {this.discountPaise = 0});
  String get id => product['id'] as String;
  int get price => product['price_paise'] as int;
  int get decimals => product['decimals'] as int? ?? 0;
  int get gross => lineAmount(price, qtyMilli);
}

class CartTotals {
  final int subtotal, discount, tax, total;
  final List<TaxSplit> lines;
  CartTotals(this.subtotal, this.discount, this.tax, this.total, this.lines);
  static CartTotals of(List<CartLine> cart, {required bool taxEnabled, required bool inclusive}) {
    var sub = 0, disc = 0, tax = 0, tot = 0;
    final splits = <TaxSplit>[];
    for (final l in cart) {
      final net = l.gross - l.discountPaise;
      final ts = taxFor(net, taxEnabled ? (l.product['tax_bp'] as int? ?? 0) : 0, inclusive: inclusive);
      splits.add(ts);
      sub += l.gross;
      disc += l.discountPaise;
      tax += ts.tax;
      tot += ts.total;
    }
    return CartTotals(sub, disc, tax, tot, splits);
  }
}

class SalesRepository {
  final Database db;
  SalesRepository(this.db);

  /// Saves sale, lines, stock movements and invoice number in ONE transaction.
  /// [idemKey] makes a double tap / retry produce exactly one sale.
  Future<String> checkout(Session s,
      {required List<CartLine> cart, required String mode, required int paid, int? tendered, Rec? customer, String? note, required String idemKey}) async {
    s.require(Perm.createSales);
    if (cart.isEmpty) throw AppError('Cart is empty');
    final existing = await db.query('sales', columns: ['id'], where: 'idem_key = ?', whereArgs: [idemKey]);
    if (existing.isNotEmpty) return existing.first['id'] as String;
    final maxPct = s.intOf('max_discount_pct');
    for (final l in cart) {
      if (l.qtyMilli <= 0) throw AppError('Invalid quantity for ${l.product['name']}');
      if (l.discountPaise < 0 || l.discountPaise > l.gross) throw AppError('Invalid discount for ${l.product['name']}');
      if (l.discountPaise > 0) {
        s.require(Perm.discounts);
        if (l.discountPaise * 100 > l.gross * maxPct) throw AppError('Discount on ${l.product['name']} exceeds the shop limit of $maxPct%.');
      }
    }
    final totals = CartTotals.of(cart, taxEnabled: s.flag('tax_enabled'), inclusive: s.flag('tax_inclusive'));
    if (paid < totals.total && !s.flag('allow_credit')) throw AppError('Amount paid is less than the bill total.');
    final saleId = newId();
    await db.transaction((t) async {
      final shop = (await t.query('shops', columns: ['invoice_prefix', 'next_invoice_no'], where: 'id = ?', whereArgs: [s.shopId])).first;
      final no = shop['next_invoice_no'] as int;
      final inv = '${shop['invoice_prefix'] ?? ''}${no.toString().padLeft(5, '0')}';
      await t.update('shops', {'next_invoice_no': no + 1}, where: 'id = ?', whereArgs: [s.shopId]);
      final paidAmt = paid > totals.total ? totals.total : paid;
      await t.insert('sales', {
        'id': saleId, 'shop_id': s.shopId, 'invoice_no': inv, 'customer_id': customer?['id'], 'customer_name': customer?['name'],
        'staff_user_id': s.userId, 'staff_name': s.userName, 'subtotal': totals.subtotal, 'discount': totals.discount, 'tax': totals.tax,
        'total': totals.total, 'payment_mode': mode, 'paid': paidAmt, 'tendered': tendered,
        'change_due': tendered != null && tendered > totals.total ? tendered - totals.total : 0,
        'status': paidAmt < totals.total ? 'credit' : 'completed', 'note': note, 'created_at': nowMs(), 'idem_key': idemKey,
      });
      for (var i = 0; i < cart.length; i++) {
        final l = cart[i];
        await t.insert('sale_items', {
          'id': newId(), 'sale_id': saleId, 'product_id': l.id, 'name': l.product['name'], 'unit': l.product['unit'], 'decimals': l.decimals,
          'qty_milli': l.qtyMilli, 'price_paise': l.price, 'cost_paise': l.product['cost_paise'] ?? 0, 'discount_paise': l.discountPaise,
          'tax_bp': s.flag('tax_enabled') ? l.product['tax_bp'] ?? 0 : 0, 'tax_paise': totals.lines[i].tax, 'line_total': totals.lines[i].total,
        });
        await StockLedger.move(t, s, l.id, 'sale', -l.qtyMilli, refId: saleId, reason: inv, allowNegative: s.flag('allow_negative_stock'), idem: '$idemKey-$i');
      }
      await audit(t, s, 'sale', '$inv ${totals.total}');
    });
    return saleId;
  }

  Future<List<Rec>> sales(Session s, {String q = '', int? from, int? to, String? mode, String? status, String? customerId}) {
    s.require(Perm.viewSales);
    final w = ['shop_id = ?'];
    final a = <Object?>[s.shopId];
    if (q.trim().isNotEmpty) {
      w.add('(invoice_no LIKE ? OR customer_name LIKE ?)');
      a.addAll(['%${q.trim()}%', '%${q.trim()}%']);
    }
    if (from != null) { w.add('created_at >= ?'); a.add(from); }
    if (to != null) { w.add('created_at < ?'); a.add(to); }
    if (mode != null) { w.add('payment_mode = ?'); a.add(mode); }
    if (status != null) { w.add('status = ?'); a.add(status); }
    if (customerId != null) { w.add('customer_id = ?'); a.add(customerId); }
    return db.query('sales', where: w.join(' AND '), whereArgs: a, orderBy: 'created_at DESC', limit: 500);
  }

  Future<({Rec sale, List<Rec> items, List<Rec> refunds})> sale(Session s, String id) async {
    final r = await db.query('sales', where: 'id = ? AND shop_id = ?', whereArgs: [id, s.shopId]);
    if (r.isEmpty) throw AppError('Sale not found');
    return (
      sale: r.first,
      items: await db.query('sale_items', where: 'sale_id = ?', whereArgs: [id]),
      refunds: await db.query('refunds', where: 'sale_id = ?', whereArgs: [id], orderBy: 'created_at'),
    );
  }

  /// Partial/full refund as a linked record. Original sale lines stay; refunded qty tracked.
  Future<void> refund(Session s, String saleId, Map<String, int> qtyByItem, {required String reason, required String mode, required bool restock}) async {
    s.require(Perm.refunds);
    if (reason.trim().isEmpty) throw AppError('Reason is required');
    await db.transaction((t) async {
      final sale = (await t.query('sales', where: 'id = ? AND shop_id = ?', whereArgs: [saleId, s.shopId])).first;
      var amount = 0;
      final refundId = newId();
      for (final e in qtyByItem.entries) {
        if (e.value <= 0) continue;
        final it = (await t.query('sale_items', where: 'id = ? AND sale_id = ?', whereArgs: [e.key, saleId])).first;
        final remaining = (it['qty_milli'] as int) - (it['refunded_milli'] as int);
        if (e.value > remaining) throw AppError('Cannot refund more than sold for ${it['name']}');
        final lineTotal = it['line_total'] as int;
        final alreadyAmt = it['refunded_amount'] as int;
        final amt = e.value == remaining ? lineTotal - alreadyAmt : (lineTotal * e.value + (it['qty_milli'] as int) ~/ 2) ~/ (it['qty_milli'] as int);
        amount += amt;
        await t.update('sale_items', {'refunded_milli': (it['refunded_milli'] as int) + e.value, 'refunded_amount': alreadyAmt + amt}, where: 'id = ?', whereArgs: [e.key]);
        if (restock && it['product_id'] != null) {
          await StockLedger.move(t, s, it['product_id'] as String, 'return', e.value, refId: refundId, reason: 'Refund ${sale['invoice_no']}', allowNegative: true);
        }
      }
      if (amount <= 0) throw AppError('Select at least one item to refund');
      final refundedTotal = (sale['refunded'] as int) + amount;
      await t.insert('refunds', {'id': refundId, 'shop_id': s.shopId, 'sale_id': saleId, 'amount': amount, 'mode': mode, 'reason': reason.trim(),
        'restock': restock ? 1 : 0, 'actor': s.userName, 'created_at': nowMs()});
      await t.update('sales', {'refunded': refundedTotal, 'status': refundedTotal >= (sale['total'] as int) ? 'refunded' : 'partially_refunded'}, where: 'id = ?', whereArgs: [saleId]);
      await audit(t, s, 'refund', '${sale['invoice_no']} $amount $reason');
    });
  }

  Future<void> recordPayment(Session s, String saleId, int amount) async {
    s.require(Perm.createSales);
    await db.transaction((t) async {
      final sale = (await t.query('sales', where: 'id = ? AND shop_id = ?', whereArgs: [saleId, s.shopId])).first;
      final due = (sale['total'] as int) - (sale['paid'] as int);
      if (amount <= 0 || amount > due) throw AppError('Enter an amount up to ${Money.fmt(due)}');
      final paid = (sale['paid'] as int) + amount;
      await t.update('sales', {'paid': paid, if (paid >= (sale['total'] as int) && sale['status'] == 'credit') 'status': 'completed'}, where: 'id = ?', whereArgs: [saleId]);
      await audit(t, s, 'credit_payment', '${sale['invoice_no']} $amount');
    });
  }
}

class PurchaseRepository {
  final Database db;
  PurchaseRepository(this.db);

  Future<List<Rec>> purchases(Session s, {String? supplierId}) {
    s.require(Perm.purchases);
    return db.query('purchases', where: 'shop_id = ?${supplierId != null ? ' AND supplier_id = ?' : ''}', whereArgs: [s.shopId, if (supplierId != null) supplierId], orderBy: 'created_at DESC');
  }

  Future<({Rec purchase, List<Rec> items})> purchase(Session s, String id) async {
    s.require(Perm.purchases);
    final r = await db.query('purchases', where: 'id = ? AND shop_id = ?', whereArgs: [id, s.shopId]);
    if (r.isEmpty) throw AppError('Purchase not found');
    return (purchase: r.first, items: await db.query('purchase_items', where: 'purchase_id = ?', whereArgs: [id]));
  }

  /// Saves a draft (editable). Lines: product row, qty milli, cost paise.
  Future<String> saveDraft(Session s, {String? id, Rec? supplier, String? refNo, required int billDate, int charges = 0, String? note,
      required List<({Rec product, int qty, int cost})> lines}) async {
    s.require(Perm.purchases);
    if (lines.isEmpty) throw AppError('Add at least one product');
    final pid = id ?? newId();
    var total = charges;
    for (final l in lines) {
      if (l.qty <= 0 || l.cost < 0) throw AppError('Invalid quantity or cost for ${l.product['name']}');
      total += lineAmount(l.cost, l.qty);
    }
    await db.transaction((t) async {
      if (id != null) {
        final ex = await t.query('purchases', where: 'id = ? AND shop_id = ? AND status = ?', whereArgs: [id, s.shopId, 'draft']);
        if (ex.isEmpty) throw AppError('Only drafts can be edited');
        await t.delete('purchase_items', where: 'purchase_id = ?', whereArgs: [id]);
        await t.update('purchases', {'supplier_id': supplier?['id'], 'supplier_name': supplier?['name'], 'ref_no': refNo, 'bill_date': billDate, 'charges': charges, 'total': total, 'note': note},
            where: 'id = ?', whereArgs: [id]);
      } else {
        await t.insert('purchases', {'id': pid, 'shop_id': s.shopId, 'supplier_id': supplier?['id'], 'supplier_name': supplier?['name'], 'ref_no': refNo,
          'bill_date': billDate, 'status': 'draft', 'charges': charges, 'total': total, 'note': note, 'created_at': nowMs()});
      }
      for (final l in lines) {
        await t.insert('purchase_items', {'id': newId(), 'purchase_id': pid, 'product_id': l.product['id'], 'name': l.product['name'], 'unit': l.product['unit'],
          'decimals': l.product['decimals'] ?? 0, 'qty_milli': l.qty, 'cost_paise': l.cost});
      }
    });
    return pid;
  }

  /// Confirm increases stock exactly once (status guard inside the transaction).
  Future<void> confirm(Session s, String id, {bool updateCost = true}) async {
    s.require(Perm.purchases);
    await db.transaction((t) async {
      final n = await t.update('purchases', {'status': 'confirmed', 'confirmed_at': nowMs()}, where: 'id = ? AND shop_id = ? AND status = ?', whereArgs: [id, s.shopId, 'draft']);
      if (n == 0) throw AppError('Purchase already confirmed');
      final items = await t.query('purchase_items', where: 'purchase_id = ?', whereArgs: [id]);
      for (final it in items) {
        await StockLedger.move(t, s, it['product_id'] as String, 'purchase', it['qty_milli'] as int, refId: id, reason: 'Purchase', allowNegative: true, idem: '$id-${it['id']}');
        if (updateCost) await t.update('products', {'cost_paise': it['cost_paise']}, where: 'id = ?', whereArgs: [it['product_id']]);
      }
      await audit(t, s, 'purchase_confirm', id);
    });
  }

  Future<void> reverse(Session s, String id, String reason) async {
    s.require(Perm.purchases);
    s.require(Perm.adjustStock);
    await db.transaction((t) async {
      final n = await t.update('purchases', {'status': 'reversed', 'note': 'Reversed: $reason'}, where: 'id = ? AND shop_id = ? AND status = ?', whereArgs: [id, s.shopId, 'confirmed']);
      if (n == 0) throw AppError('Only confirmed purchases can be reversed');
      for (final it in await t.query('purchase_items', where: 'purchase_id = ?', whereArgs: [id])) {
        await StockLedger.move(t, s, it['product_id'] as String, 'purchase_reversal', -(it['qty_milli'] as int), refId: id, reason: reason, allowNegative: true);
      }
      await audit(t, s, 'purchase_reverse', '$id $reason');
    });
  }

  Future<void> deleteDraft(Session s, String id) async {
    s.require(Perm.purchases);
    await db.delete('purchases', where: 'id = ? AND shop_id = ? AND status = ?', whereArgs: [id, s.shopId, 'draft']);
  }
}

/// Customers and suppliers share the same shape.
class PartyRepository {
  final Database db;
  final String table;
  PartyRepository(this.db, this.table);
  String get perm => table == 'customers' ? Perm.customers : Perm.purchases;

  Future<List<Rec>> list(Session s, {String q = ''}) => db.query(table,
      where: 'shop_id = ? AND archived = 0 AND (name LIKE ? OR IFNULL(phone, \'\') LIKE ?)', whereArgs: [s.shopId, '%$q%', '%$q%'], orderBy: 'name COLLATE NOCASE');

  Future<Rec?> get(Session s, String id) async {
    final r = await db.query(table, where: 'id = ? AND shop_id = ?', whereArgs: [id, s.shopId]);
    return r.isEmpty ? null : r.first;
  }

  Future<String> save(Session s, Rec data, {String? id}) async {
    s.require(perm);
    if ((data['name'] as String? ?? '').trim().isEmpty) throw AppError('Name is required');
    final phone = (data['phone'] as String? ?? '').trim();
    if (phone.isNotEmpty) {
      final dup = await db.query(table, where: 'shop_id = ? AND phone = ? AND id <> ? AND archived = 0', whereArgs: [s.shopId, phone, id ?? '']);
      if (dup.isNotEmpty) throw AppError('${dup.first['name']} already uses this phone number.');
    }
    if (id == null) {
      final nid = newId();
      await db.insert(table, {...data, 'id': nid, 'shop_id': s.shopId, 'created_at': nowMs()});
      return nid;
    }
    await db.update(table, data, where: 'id = ? AND shop_id = ?', whereArgs: [id, s.shopId]);
    return id;
  }

  Future<void> archive(Session s, String id) async {
    s.require(perm);
    await db.update(table, {'archived': 1}, where: 'id = ? AND shop_id = ?', whereArgs: [id, s.shopId]);
  }
}

class StaffRepository {
  final Database db;
  StaffRepository(this.db);

  Future<List<Rec>> staff(Session s) {
    s.require(Perm.staff);
    return db.rawQuery('SELECT m.*, u.name, u.email, u.phone FROM members m JOIN users u ON u.id = m.user_id WHERE m.shop_id = ? ORDER BY m.role DESC, u.name', [s.shopId]);
  }

  Future<void> addStaff(Session s, Rec user, List<String> perms) async {
    s.require(Perm.staff);
    if (!s.isOwner && perms.contains(Perm.staff)) throw AppError('Only the owner can grant staff management.');
    await db.transaction((t) async {
      await t.insert('members', {'id': newId(), 'shop_id': s.shopId, 'user_id': user['id'], 'role': 'staff', 'permissions': perms.join(','), 'active': 1});
      await audit(t, s, 'staff_add', user['email'] as String);
    });
  }

  Future<void> update(Session s, String memberId, {List<String>? perms, bool? active}) async {
    s.require(Perm.staff);
    final m = (await db.query('members', where: 'id = ? AND shop_id = ?', whereArgs: [memberId, s.shopId])).first;
    if (m['role'] == 'owner') throw AppError('The owner cannot be changed.');
    if (m['user_id'] == s.userId) throw AppError('You cannot change your own access.');
    if (perms != null && perms.contains(Perm.staff) && !s.isOwner) throw AppError('Only the owner can grant staff management.');
    await db.transaction((t) async {
      await t.update('members', {if (perms != null) 'permissions': perms.join(','), if (active != null) 'active': active ? 1 : 0}, where: 'id = ?', whereArgs: [memberId]);
      await audit(t, s, 'staff_update', '$memberId perms=${perms?.join('|')} active=$active');
    });
  }

  Future<List<Rec>> auditLog(Session s) {
    s.requireOwner();
    return db.query('audit_log', where: 'shop_id = ?', whereArgs: [s.shopId], orderBy: 'created_at DESC', limit: 300);
  }
}

class ReportRepository {
  final Database db;
  ReportRepository(this.db);

  Future<Rec> summary(Session s, int from, int to) async {
    final r = await db.rawQuery('''SELECT COUNT(*) AS bills, IFNULL(SUM(total),0) AS gross, IFNULL(SUM(refunded),0) AS refunded,
      IFNULL(SUM(discount),0) AS discount, IFNULL(SUM(tax),0) AS tax, IFNULL(SUM(total - paid),0) AS due
      FROM sales WHERE shop_id = ? AND created_at >= ? AND created_at < ?''', [s.shopId, from, to]);
    final cost = await db.rawQuery('''SELECT IFNULL(SUM((i.cost_paise * (i.qty_milli - i.refunded_milli)) / 1000),0) AS cogs,
      IFNULL(SUM(i.line_total - i.refunded_amount - i.tax_paise),0) AS net_ex_tax, SUM(CASE WHEN i.cost_paise = 0 THEN 1 ELSE 0 END) AS no_cost
      FROM sale_items i JOIN sales s ON s.id = i.sale_id WHERE s.shop_id = ? AND s.created_at >= ? AND s.created_at < ?''', [s.shopId, from, to]);
    return {...r.first, ...cost.first};
  }

  Future<List<Rec>> byMode(Session s, int from, int to) => db.rawQuery(
      'SELECT payment_mode, COUNT(*) AS bills, SUM(total - refunded) AS amount FROM sales WHERE shop_id = ? AND created_at >= ? AND created_at < ? GROUP BY payment_mode ORDER BY amount DESC',
      [s.shopId, from, to]);

  Future<List<Rec>> topProducts(Session s, int from, int to) => db.rawQuery('''SELECT i.name, i.unit, MAX(i.decimals) AS decimals, SUM(i.qty_milli - i.refunded_milli) AS qty,
      SUM(i.line_total - i.refunded_amount) AS amount FROM sale_items i JOIN sales s ON s.id = i.sale_id
      WHERE s.shop_id = ? AND s.created_at >= ? AND s.created_at < ? GROUP BY i.product_id, i.name, i.unit ORDER BY amount DESC LIMIT 20''', [s.shopId, from, to]);

  Future<List<Rec>> daily(Session s, int from, int to) => db.rawQuery('''SELECT strftime('%Y-%m-%d', created_at / 1000, 'unixepoch', 'localtime') AS day,
      COUNT(*) AS bills, SUM(total - refunded) AS amount FROM sales WHERE shop_id = ? AND created_at >= ? AND created_at < ? GROUP BY day ORDER BY day''', [s.shopId, from, to]);

  Future<Rec> purchasesSummary(Session s, int from, int to) async => (await db.rawQuery(
      "SELECT COUNT(*) AS cnt, IFNULL(SUM(total),0) AS amount FROM purchases WHERE shop_id = ? AND status = 'confirmed' AND confirmed_at >= ? AND confirmed_at < ?",
      [s.shopId, from, to])).first;

  Future<Rec> refundsSummary(Session s, int from, int to) async => (await db.rawQuery(
      'SELECT COUNT(*) AS cnt, IFNULL(SUM(amount),0) AS amount FROM refunds WHERE shop_id = ? AND created_at >= ? AND created_at < ?', [s.shopId, from, to])).first;

  Future<int> pendingDrafts(Session s) async =>
      Sqflite.firstIntValue(await db.rawQuery("SELECT COUNT(*) FROM purchases WHERE shop_id = ? AND status = 'draft'", [s.shopId])) ?? 0;
}
