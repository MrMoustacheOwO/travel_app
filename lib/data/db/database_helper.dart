import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

/// Обертка над локальной SQLite базой данных.
///
/// Вся работа с данными в приложении идет через репозитории
/// (см. lib/data/repositories), а не напрямую через этот класс —
/// это позволяет в будущем заменить локальную реализацию репозитория
/// на реализацию, которая обращается к серверному REST API / БД,
/// не меняя код экранов и провайдеров.
class DatabaseHelper {
  DatabaseHelper._internal();
  static final DatabaseHelper instance = DatabaseHelper._internal();

  static const _dbName = 'travel_expenses.db';
  static const _dbVersion = 14;

  Database? _database;

  Future<Database> get database async {
    _database ??= await _initDatabase();
    return _database!;
  }

  static Future<void> resetDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, _dbName);
    await deleteDatabase(path);
    instance._database = null;
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, _dbName);
    return openDatabase(
      path,
      version: _dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE users (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        email TEXT NOT NULL UNIQUE,
        password_hash TEXT NOT NULL,
        password_salt TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE user_sessions (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        created_at TEXT NOT NULL,
        is_active INTEGER NOT NULL DEFAULT 1,
        FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE trips (
        id TEXT PRIMARY KEY,
        user_id TEXT,
        organizer_id TEXT,
        name TEXT NOT NULL,
        start_date TEXT NOT NULL,
        end_date TEXT NOT NULL,
        people_count INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL,
        synced INTEGER NOT NULL DEFAULT 0,
        remote_id TEXT,
        membership_id TEXT,
        membership_status TEXT,
        FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE participants (
        id TEXT PRIMARY KEY,
        trip_id TEXT NOT NULL,
        user_id TEXT,
        name TEXT NOT NULL,
        contact TEXT,
        notes TEXT,
        status TEXT NOT NULL DEFAULT 'confirmed',        role TEXT NOT NULL DEFAULT 'participant',        synced INTEGER NOT NULL DEFAULT 0,
        remote_id TEXT,
        FOREIGN KEY (trip_id) REFERENCES trips (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE activities (
        id TEXT PRIMARY KEY,
        trip_id TEXT NOT NULL,
        name TEXT NOT NULL,
        category TEXT NOT NULL,
        date_time TEXT NOT NULL,
        end_date_time TEXT,
        location TEXT,
        description TEXT,
        cost REAL NOT NULL DEFAULT 0,
        is_main INTEGER NOT NULL DEFAULT 0,
        is_completed INTEGER NOT NULL DEFAULT 0,
        transport_type TEXT,
        ticket_number TEXT,
        transport_number TEXT,
        origin TEXT,
        destination TEXT,
        departure_date TEXT,
        arrival_date TEXT,
        created_by TEXT,
        scope TEXT NOT NULL DEFAULT 'shared',
        synced INTEGER NOT NULL DEFAULT 0,
        remote_id TEXT,
        FOREIGN KEY (trip_id) REFERENCES trips (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE expenses (
        id TEXT PRIMARY KEY,
        trip_id TEXT NOT NULL,
        activity_id TEXT,
        category TEXT NOT NULL,
        name TEXT NOT NULL,
        amount REAL NOT NULL DEFAULT 0,
        date TEXT NOT NULL,
        comment TEXT,
        paid_by_participant_id TEXT,
        confirmation TEXT NOT NULL DEFAULT 'confirmed',
        payment_type TEXT NOT NULL DEFAULT 'additional',
        transport_type TEXT,
        ticket_number TEXT,
        transport_number TEXT,
        origin TEXT,
        destination TEXT,
        quantity INTEGER NOT NULL DEFAULT 1,
        unit_price REAL NOT NULL DEFAULT 0,
        departure_date TEXT,
        arrival_date TEXT,
        created_by TEXT,
        scope TEXT NOT NULL DEFAULT 'shared',
        synced INTEGER NOT NULL DEFAULT 0,
        remote_id TEXT,
        FOREIGN KEY (trip_id) REFERENCES trips (id) ON DELETE CASCADE,
        FOREIGN KEY (activity_id) REFERENCES activities (id) ON DELETE SET NULL,
        FOREIGN KEY (paid_by_participant_id) REFERENCES participants (id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE expense_payments (
        id TEXT PRIMARY KEY,
        expense_id TEXT NOT NULL,
        trip_id TEXT NOT NULL,
        participant_id TEXT NOT NULL,
        created_by TEXT NOT NULL,
        amount REAL NOT NULL,
        paid_at TEXT NOT NULL,
        synced INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (expense_id) REFERENCES expenses (id) ON DELETE CASCADE
      )
    ''');

    await _createLinkTables(db);

    await db.execute('''
      CREATE TABLE profile (
        id TEXT PRIMARY KEY,
        user_id TEXT UNIQUE,
        name TEXT,
        email TEXT,
        photo_path TEXT,
        synced INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
      )
    ''');

    await _createSyncQueue(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE activities ADD COLUMN transport_type TEXT');
      await db.execute('ALTER TABLE activities ADD COLUMN ticket_number TEXT');
      await db
          .execute('ALTER TABLE activities ADD COLUMN transport_number TEXT');
      await db.execute('ALTER TABLE activities ADD COLUMN departure_date TEXT');
      await db.execute('ALTER TABLE activities ADD COLUMN arrival_date TEXT');
      await db.execute('ALTER TABLE expenses ADD COLUMN transport_type TEXT');
      await db.execute('ALTER TABLE expenses ADD COLUMN ticket_number TEXT');
      await db.execute('ALTER TABLE expenses ADD COLUMN transport_number TEXT');
      await db.execute('ALTER TABLE expenses ADD COLUMN departure_date TEXT');
      await db.execute('ALTER TABLE expenses ADD COLUMN arrival_date TEXT');
      await _createLinkTables(db);
    }
    if (oldVersion < 3) {
      await db.execute(
          'ALTER TABLE activities ADD COLUMN is_main INTEGER NOT NULL DEFAULT 0');
      await db.execute(
          'ALTER TABLE activities ADD COLUMN is_completed INTEGER NOT NULL DEFAULT 0');
      await db.execute('''
        UPDATE activities
        SET is_completed = 1
        WHERE id IN (
          SELECT activity_id FROM expenses WHERE activity_id IS NOT NULL
        )
      ''');
    }
    if (oldVersion < 4) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS users (
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          email TEXT NOT NULL UNIQUE,
          password_hash TEXT NOT NULL,
          password_salt TEXT NOT NULL,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL
        )
      ''');
      await db.execute('''
        CREATE TABLE IF NOT EXISTS user_sessions (
          id TEXT PRIMARY KEY,
          user_id TEXT NOT NULL,
          created_at TEXT NOT NULL,
          is_active INTEGER NOT NULL DEFAULT 1,
          FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
        )
      ''');
      await db.execute('ALTER TABLE trips ADD COLUMN user_id TEXT');
      await db.execute('''
        CREATE TABLE IF NOT EXISTS profile (
          id TEXT PRIMARY KEY,
          user_id TEXT UNIQUE,
          name TEXT,
          email TEXT,
          photo_path TEXT,
          FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
        )
      ''');
    }
    if (oldVersion < 5) {
      await db.execute(
        "ALTER TABLE participants ADD COLUMN role TEXT NOT NULL DEFAULT 'participant'",
      );
    }
    if (oldVersion < 6) {
      await _createSyncQueue(db);
    }
    if (oldVersion < 7) {
      await db.execute(
        'ALTER TABLE profile ADD COLUMN synced INTEGER NOT NULL DEFAULT 0',
      );
    }
    if (oldVersion >= 6 && oldVersion < 8) {
      await db.execute('ALTER TABLE pending_deletions ADD COLUMN user_id TEXT');
    }
    if (oldVersion < 9) {
      await db.execute('ALTER TABLE trips ADD COLUMN organizer_id TEXT');
      await db.execute('ALTER TABLE participants ADD COLUMN user_id TEXT');
      await db.execute('UPDATE trips SET organizer_id = user_id');
    }
    if (oldVersion < 10) {
      await db.execute('ALTER TABLE trips ADD COLUMN membership_id TEXT');
      await db.execute('ALTER TABLE trips ADD COLUMN membership_status TEXT');
      await db.execute('ALTER TABLE activities ADD COLUMN created_by TEXT');
      await db.execute(
        "ALTER TABLE activities ADD COLUMN scope TEXT NOT NULL DEFAULT 'shared'",
      );
      await db.execute('ALTER TABLE expenses ADD COLUMN created_by TEXT');
      await db.execute(
        "ALTER TABLE expenses ADD COLUMN scope TEXT NOT NULL DEFAULT 'shared'",
      );
    }
    if (oldVersion < 11) {
      await db.execute('ALTER TABLE activities ADD COLUMN origin TEXT');
      await db.execute('ALTER TABLE activities ADD COLUMN destination TEXT');
      await db.execute('ALTER TABLE expenses ADD COLUMN origin TEXT');
      await db.execute('ALTER TABLE expenses ADD COLUMN destination TEXT');
      await db.execute(
        'ALTER TABLE expenses ADD COLUMN quantity INTEGER NOT NULL DEFAULT 1',
      );
      await db.execute(
        'ALTER TABLE expenses ADD COLUMN unit_price REAL NOT NULL DEFAULT 0',
      );
      await db.execute(
        'UPDATE expenses SET unit_price = amount WHERE amount > 0',
      );
    }
    if (oldVersion < 12) {
      await db.execute('ALTER TABLE activities ADD COLUMN end_date_time TEXT');
    }
    if (oldVersion < 13) {
      await db.execute('''
        CREATE TABLE expense_payments (
          id TEXT PRIMARY KEY,
          expense_id TEXT NOT NULL,
          trip_id TEXT NOT NULL,
          participant_id TEXT NOT NULL,
          created_by TEXT NOT NULL,
          amount REAL NOT NULL,
          paid_at TEXT NOT NULL,
          synced INTEGER NOT NULL DEFAULT 0,
          FOREIGN KEY (expense_id) REFERENCES expenses (id) ON DELETE CASCADE
        )
      ''');
    }
    if (oldVersion < 14) {
      await db.execute(
        "ALTER TABLE expenses ADD COLUMN payment_type TEXT NOT NULL DEFAULT 'additional'",
      );
      if (oldVersion >= 13) {
        await db.execute('''
          CREATE TABLE expense_payments_new (
            id TEXT PRIMARY KEY,
            expense_id TEXT NOT NULL,
            trip_id TEXT NOT NULL,
            participant_id TEXT NOT NULL,
            created_by TEXT NOT NULL,
            amount REAL NOT NULL,
            paid_at TEXT NOT NULL,
            synced INTEGER NOT NULL DEFAULT 0,
            FOREIGN KEY (expense_id) REFERENCES expenses (id) ON DELETE CASCADE
          )
        ''');
        await db.execute('''
          INSERT INTO expense_payments_new (
            id, expense_id, trip_id, participant_id, created_by, amount, paid_at, synced
          )
          SELECT id, expense_id, trip_id, participant_id, created_by, amount, paid_at, synced
          FROM expense_payments
        ''');
        await db.execute('DROP TABLE expense_payments');
        await db.execute(
          'ALTER TABLE expense_payments_new RENAME TO expense_payments',
        );
      }
    }
  }

  Future<void> _createSyncQueue(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS pending_deletions (
        table_name TEXT NOT NULL,
        record_id TEXT NOT NULL,
        user_id TEXT,
        PRIMARY KEY (table_name, record_id)
      )
    ''');
  }

  Future<void> _createLinkTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS activity_participants (
        activity_id TEXT NOT NULL,
        participant_id TEXT NOT NULL,
        PRIMARY KEY (activity_id, participant_id)
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS expense_participants (
        expense_id TEXT NOT NULL,
        participant_id TEXT NOT NULL,
        PRIMARY KEY (expense_id, participant_id)
      )
    ''');
  }

  Future<void> close() async {
    final db = _database;
    if (db != null) {
      await db.close();
      _database = null;
    }
  }
}
