import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Local SQLite store. All shop-owned rows carry shop_id (tenant isolation).
class AppDatabase {
  static const name = 'dukans_india.db';
  static const version = 1;
  Database? _db;
  Database get db => _db!;

  Future<String> path() async => p.join(await getDatabasesPath(), name);

  Future<void> open() async {
    _db = await openDatabase(await path(), version: version, onCreate: _create,
        onConfigure: (d) => d.execute('PRAGMA foreign_keys = ON'));
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  static Future<void> _create(Database d, int v) async {
    final b = d.batch();
    b.execute('''CREATE TABLE users(id TEXT PRIMARY KEY, name TEXT NOT NULL, email TEXT NOT NULL UNIQUE,
      phone TEXT, pass_hash TEXT NOT NULL, salt TEXT NOT NULL, recovery_hash TEXT, failed INTEGER DEFAULT 0,
      locked_until INTEGER DEFAULT 0, created_at INTEGER NOT NULL)''');
    b.execute('''CREATE TABLE shops(id TEXT PRIMARY KEY, owner_user_id TEXT NOT NULL, name TEXT NOT NULL,
      owner_name TEXT, phone TEXT, email TEXT, address TEXT, city TEXT, state TEXT, pin TEXT, country TEXT DEFAULT 'India',
      business_type TEXT, gstin TEXT, currency TEXT DEFAULT 'INR', timezone TEXT DEFAULT 'Asia/Kolkata',
      receipt_header TEXT, receipt_footer TEXT, invoice_prefix TEXT DEFAULT 'INV-', next_invoice_no INTEGER DEFAULT 1,
      tax_enabled INTEGER DEFAULT 0, tax_inclusive INTEGER DEFAULT 1, allow_negative_stock INTEGER DEFAULT 0,
      max_discount_pct INTEGER DEFAULT 20, allow_credit INTEGER DEFAULT 0, paper_width INTEGER DEFAULT 58,
      payment_modes TEXT DEFAULT 'Cash,UPI,Card,Other', created_at INTEGER NOT NULL)''');
    b.execute('''CREATE TABLE members(id TEXT PRIMARY KEY, shop_id TEXT NOT NULL REFERENCES shops(id) ON DELETE CASCADE,
      user_id TEXT NOT NULL, role TEXT NOT NULL, permissions TEXT DEFAULT '', active INTEGER DEFAULT 1,
      last_active INTEGER, UNIQUE(shop_id, user_id))''');
    b.execute('''CREATE TABLE categories(id TEXT PRIMARY KEY, shop_id TEXT NOT NULL REFERENCES shops(id) ON DELETE CASCADE,
      name TEXT NOT NULL, sort INTEGER DEFAULT 0, archived INTEGER DEFAULT 0)''');
    b.execute('''CREATE TABLE units(id TEXT PRIMARY KEY, shop_id TEXT NOT NULL REFERENCES shops(id) ON DELETE CASCADE,
      code TEXT NOT NULL, name TEXT NOT NULL, decimals INTEGER DEFAULT 0, UNIQUE(shop_id, code))''');
    b.execute('''CREATE TABLE suppliers(id TEXT PRIMARY KEY, shop_id TEXT NOT NULL REFERENCES shops(id) ON DELETE CASCADE,
      name TEXT NOT NULL, contact TEXT, phone TEXT, email TEXT, address TEXT, archived INTEGER DEFAULT 0, created_at INTEGER)''');
    b.execute('''CREATE TABLE customers(id TEXT PRIMARY KEY, shop_id TEXT NOT NULL REFERENCES shops(id) ON DELETE CASCADE,
      name TEXT NOT NULL, phone TEXT, email TEXT, address TEXT, archived INTEGER DEFAULT 0, created_at INTEGER)''');
    b.execute('''CREATE TABLE products(id TEXT PRIMARY KEY, shop_id TEXT NOT NULL REFERENCES shops(id) ON DELETE CASCADE,
      name TEXT NOT NULL, sku TEXT, barcode TEXT, category_id TEXT, brand TEXT, description TEXT,
      cost_paise INTEGER DEFAULT 0, price_paise INTEGER NOT NULL, mrp_paise INTEGER, tax_bp INTEGER DEFAULT 0,
      unit TEXT NOT NULL DEFAULT 'pcs', stock_milli INTEGER DEFAULT 0, low_stock_milli INTEGER DEFAULT 0,
      supplier_id TEXT, loose INTEGER DEFAULT 0, active INTEGER DEFAULT 1, archived INTEGER DEFAULT 0,
      created_at INTEGER, updated_at INTEGER)''');
    b.execute('CREATE INDEX ix_prod_shop ON products(shop_id, name)');
    b.execute('CREATE UNIQUE INDEX ux_prod_sku ON products(shop_id, sku) WHERE sku IS NOT NULL AND sku <> \'\'');
    b.execute('CREATE UNIQUE INDEX ux_prod_bc ON products(shop_id, barcode) WHERE barcode IS NOT NULL AND barcode <> \'\'');
    b.execute('''CREATE TABLE sales(id TEXT PRIMARY KEY, shop_id TEXT NOT NULL REFERENCES shops(id) ON DELETE CASCADE,
      invoice_no TEXT NOT NULL, customer_id TEXT, customer_name TEXT, staff_user_id TEXT, staff_name TEXT,
      subtotal INTEGER, discount INTEGER, tax INTEGER, total INTEGER, payment_mode TEXT, paid INTEGER, tendered INTEGER,
      change_due INTEGER, refunded INTEGER DEFAULT 0, status TEXT NOT NULL, note TEXT, created_at INTEGER NOT NULL,
      idem_key TEXT UNIQUE, UNIQUE(shop_id, invoice_no))''');
    b.execute('CREATE INDEX ix_sales_shop ON sales(shop_id, created_at)');
    b.execute('''CREATE TABLE sale_items(id TEXT PRIMARY KEY, sale_id TEXT NOT NULL REFERENCES sales(id) ON DELETE CASCADE,
      product_id TEXT, name TEXT NOT NULL, unit TEXT, decimals INTEGER DEFAULT 0, qty_milli INTEGER NOT NULL,
      price_paise INTEGER NOT NULL, cost_paise INTEGER DEFAULT 0, discount_paise INTEGER DEFAULT 0, tax_bp INTEGER DEFAULT 0,
      tax_paise INTEGER DEFAULT 0, line_total INTEGER NOT NULL, refunded_milli INTEGER DEFAULT 0, refunded_amount INTEGER DEFAULT 0)''');
    b.execute('''CREATE TABLE refunds(id TEXT PRIMARY KEY, shop_id TEXT NOT NULL REFERENCES shops(id) ON DELETE CASCADE,
      sale_id TEXT NOT NULL, amount INTEGER NOT NULL, mode TEXT, reason TEXT, restock INTEGER, actor TEXT, created_at INTEGER)''');
    b.execute('''CREATE TABLE purchases(id TEXT PRIMARY KEY, shop_id TEXT NOT NULL REFERENCES shops(id) ON DELETE CASCADE,
      supplier_id TEXT, supplier_name TEXT, ref_no TEXT, bill_date INTEGER, status TEXT NOT NULL, charges INTEGER DEFAULT 0,
      total INTEGER DEFAULT 0, note TEXT, created_at INTEGER, confirmed_at INTEGER)''');
    b.execute('''CREATE TABLE purchase_items(id TEXT PRIMARY KEY, purchase_id TEXT NOT NULL REFERENCES purchases(id) ON DELETE CASCADE,
      product_id TEXT NOT NULL, name TEXT, unit TEXT, decimals INTEGER DEFAULT 0, qty_milli INTEGER NOT NULL, cost_paise INTEGER NOT NULL)''');
    b.execute('''CREATE TABLE stock_movements(id TEXT PRIMARY KEY, shop_id TEXT NOT NULL REFERENCES shops(id) ON DELETE CASCADE,
      product_id TEXT NOT NULL, type TEXT NOT NULL, change_milli INTEGER NOT NULL, before_milli INTEGER, after_milli INTEGER,
      ref_id TEXT, reason TEXT, actor TEXT, created_at INTEGER NOT NULL, idem_key TEXT UNIQUE)''');
    b.execute('CREATE INDEX ix_mov_prod ON stock_movements(product_id, created_at)');
    b.execute('''CREATE TABLE audit_log(id TEXT PRIMARY KEY, shop_id TEXT, actor TEXT, action TEXT, detail TEXT, created_at INTEGER)''');
    await b.commit(noResult: true);
  }
}
