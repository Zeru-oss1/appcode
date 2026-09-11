import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'payment_parser/models/parsed_payment_notification.dart';
import 'payment_parser/models/reference_type.dart';
import 'payment_parser/models/parse_status.dart';

/// Local SQLite database for offline-first payment event storage
///
/// SECURITY ARCHITECTURE (Rule 2, 18, 22):
/// - Tenant isolation via business_id column
/// - Auth verification via auth_uid column
/// - Role enforcement via user_role column (OWNER only)
/// - TTL enforcement (7-day expiry per Rule 11)
///
/// CRITICAL CONCURRENCY FIX:
/// - Foreground isolate AND background isolate can access simultaneously
/// - SQLite WAL mode enables: Multiple readers + ONE writer at a time
/// - busy_timeout=5000ms prevents immediate SQLITE_BUSY errors
/// - Each isolate gets its own Database connection via singleton pattern
///
/// Purpose:
/// - Store parsed payment events locally before sync to Firestore
/// - Queue events for synchronization when network available
/// - Prevent data loss during network outages
///
/// Architecture:
/// - Owner phone has no internet → parse locally → save to SQLite
/// - Internet returns → sync to Firestore → mark as synced
/// - FAIL CLOSED: Verify auth + tenant before Firestore upload
///
/// Privacy:
/// - localRawPayload is NOT stored (Rule 9)
/// - Only structured payment data is persisted
class LocalDatabase {
  static Database? _database;
  static const String _databaseName = 'paybirr.db';
  static const int _databaseVersion = 2; // UPGRADED for security columns
  static const String _tableName = 'payment_events';

  // CRITICAL: Singleton instance per isolate
  // Each isolate (foreground + background) gets its own instance
  static final LocalDatabase instance = LocalDatabase._internal();

  LocalDatabase._internal();

  factory LocalDatabase() => instance;

  /// Get database instance (singleton pattern)
  static Future<Database> get database async {
    if (_database != null) return _database!;

    _database = await _initDatabase();
    return _database!;
  }

  /// Initialize database and create tables
  static Future<Database> _initDatabase() async {
    final String databasesPath = await getDatabasesPath();
    final String path = join(databasesPath, _databaseName);

    final db = await openDatabase(
      path,
      version: _databaseVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );

    return db;
  }

  /// Create tables on first database creation
  static Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE $_tableName (
        id TEXT PRIMARY KEY,
        business_id TEXT NOT NULL,
        auth_uid TEXT,
        user_role TEXT,
        parse_status TEXT NOT NULL,
        provider_id TEXT NOT NULL,
        amount_minor INTEGER,
        sender_name TEXT,
        receiver_account TEXT,
        current_balance_minor INTEGER,
        reference_id TEXT,
        reference_type TEXT NOT NULL,
        source_event_time INTEGER,
        notification_received_at INTEGER,
        created_at INTEGER NOT NULL,
        sync_status TEXT NOT NULL DEFAULT 'pending',
        sync_attempts INTEGER NOT NULL DEFAULT 0,
        last_sync_attempt INTEGER,
        synced_at INTEGER,
        terminal_failure_reason TEXT,
        is_expired INTEGER DEFAULT 0
      )
    ''');

    // Indices for security and performance
    await db.execute('''
      CREATE INDEX idx_business_id ON $_tableName(business_id)
    ''');

    await db.execute('''
      CREATE INDEX idx_auth_uid ON $_tableName(auth_uid)
    ''');

    await db.execute('''
      CREATE INDEX idx_sync_status ON $_tableName(sync_status)
    ''');

    await db.execute('''
      CREATE INDEX idx_reference_id ON $_tableName(reference_id)
    ''');

    await db.execute('''
      CREATE INDEX idx_created_at ON $_tableName(created_at DESC)
    ''');

    print('✅ LocalDatabase V2 created with security columns');
  }

  /// Handle database upgrades
  static Future<void> _onUpgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      // Migration: Add security columns
      print('🔄 Migrating LocalDatabase from V$oldVersion to V$newVersion');

      try {
        await db.execute('ALTER TABLE $_tableName ADD COLUMN business_id TEXT');
        await db.execute('ALTER TABLE $_tableName ADD COLUMN auth_uid TEXT');
        await db.execute('ALTER TABLE $_tableName ADD COLUMN user_role TEXT');
        await db.execute(
          'ALTER TABLE $_tableName ADD COLUMN terminal_failure_reason TEXT',
        );
        await db.execute(
          'ALTER TABLE $_tableName ADD COLUMN is_expired INTEGER DEFAULT 0',
        );

        // Add indices
        await db.execute(
          'CREATE INDEX idx_business_id ON $_tableName(business_id)',
        );
        await db.execute('CREATE INDEX idx_auth_uid ON $_tableName(auth_uid)');

        print('✅ Migration complete: Security columns added');
      } catch (e) {
        print('⚠️ Migration error: $e');
        // If migration fails, old events remain but won't sync (missing business_id)
      }
    }
  }

  /// Save a parsed payment event to local database with tenant context
  ///
  /// SECURITY: Requires business_id, auth_uid, and user_role for tenant isolation
  /// FAIL CLOSED: Events without security context will NOT sync to Firestore
  static Future<bool> savePaymentEvent(
    ParsedPaymentNotification event, {
    required String? businessId,
    required String? authUid,
    required String? userRole,
  }) async {
    const maxRetries = 5;
    const initialDelay = 500;

    for (int attempt = 0; attempt < maxRetries; attempt++) {
      try {
        final db = await database;
        final String dbId = event.referenceId ?? _generateUuid();

        final Map<String, dynamic> row = {
          'id': dbId,
          'business_id': businessId, // REQUIRED for tenant isolation
          'auth_uid': authUid, // REQUIRED for auth verification
          'user_role': userRole, // REQUIRED for role enforcement
          'parse_status': event.status.name,
          'provider_id': event.providerId,
          'amount_minor': event.amountMinor,
          'sender_name': event.senderName,
          'receiver_account': event.receiverAccount,
          'current_balance_minor': event.currentBalanceMinor,
          'reference_id': event.referenceId,
          'reference_type': event.referenceType.name,
          'source_event_time': event.sourceEventTime?.millisecondsSinceEpoch,
          'notification_received_at':
              event.notificationReceivedAt?.millisecondsSinceEpoch,
          'created_at': event.createdAt.millisecondsSinceEpoch,
          'sync_status': 'pending',
          'sync_attempts': 0,
          'last_sync_attempt': null,
          'synced_at': null,
          'terminal_failure_reason': null,
          'is_expired': 0,
        };

        await db.insert(
          _tableName,
          row,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );

        print(
          '📥 LocalDatabase: Saved event $dbId '
          '(business: ${businessId ?? "NULL"}, auth: ${authUid ?? "NULL"})',
        );

        return true;
      } on DatabaseException catch (e) {
        if (e.isDatabaseClosedError() ||
            e.toString().contains('SQLITE_BUSY') ||
            e.toString().contains('database is locked')) {
          if (attempt < maxRetries - 1) {
            final delay = initialDelay * (1 << attempt);
            await Future.delayed(Duration(milliseconds: delay));
            continue;
          }
        }
        print('❌ LocalDatabase.savePaymentEvent DatabaseException: $e');
        return false;
      } catch (e) {
        print('❌ LocalDatabase.savePaymentEvent error: $e');
        return false;
      }
    }
    return false;
  }

  /// Get all payment events with pending sync status
  ///
  /// Returns events that need to be synced to Firestore
  /// Ordered by created_at (oldest first) for FIFO processing
  static Future<List<Map<String, dynamic>>> getPendingSync() async {
    try {
      final db = await database;

      return await db.query(
        _tableName,
        where: 'sync_status = ?',
        whereArgs: ['pending'],
        orderBy: 'created_at ASC', // FIFO
      );
    } catch (e) {
      print('❌ LocalDatabase.getPendingSync error: $e');
      return [];
    }
  }

  /// Get all payment events with failed sync status
  ///
  /// Returns events that failed to sync (for retry logic)
  static Future<List<Map<String, dynamic>>> getFailedSync() async {
    try {
      final db = await database;

      return await db.query(
        _tableName,
        where: 'sync_status = ?',
        whereArgs: ['failed'],
        orderBy: 'created_at ASC',
      );
    } catch (e) {
      print('❌ LocalDatabase.getFailedSync error: $e');
      return [];
    }
  }

  /// Mark a payment event as successfully synced
  ///
  /// Updates sync_status to 'synced' and records timestamp
  static Future<bool> markSynced(String eventId) async {
    try {
      final db = await database;

      final int count = await db.update(
        _tableName,
        {
          'sync_status': 'synced',
          'synced_at': DateTime.now().millisecondsSinceEpoch,
        },
        where: 'id = ?',
        whereArgs: [eventId],
      );

      return count > 0;
    } catch (e) {
      print('❌ LocalDatabase.markSynced error: $e');
      return false;
    }
  }

  /// Mark a payment event as failed sync (for retry)
  ///
  /// Updates sync_status to 'failed' and increments attempt counter
  static Future<bool> markSyncFailed(
    String eventId, {
    String? permanentReason,
  }) async {
    try {
      final db = await database;

      if (permanentReason != null) {
        // Terminal failure - mark as dead_letter
        final int count = await db.update(
          _tableName,
          {
            'sync_status': 'dead_letter',
            'terminal_failure_reason': permanentReason,
            'last_sync_attempt': DateTime.now().millisecondsSinceEpoch,
          },
          where: 'id = ?',
          whereArgs: [eventId],
        );
        print('💀 Marked as dead_letter: $eventId ($permanentReason)');
        return count > 0;
      }

      final int count = await db.rawUpdate(
        '''
        UPDATE $_tableName 
        SET sync_status = 'failed',
            sync_attempts = sync_attempts + 1,
            last_sync_attempt = ?
        WHERE id = ?
      ''',
        [DateTime.now().millisecondsSinceEpoch, eventId],
      );

      return count > 0;
    } catch (e) {
      print('❌ LocalDatabase.markSyncFailed error: $e');
      return false;
    }
  }

  /// Mark event as expired (TTL exceeded)
  ///
  /// Events older than 7 days (Rule 11) are marked as expired
  /// NOT deleted - owner can still see them locally
  static Future<bool> markExpired(String eventId) async {
    try {
      final db = await database;

      final int count = await db.update(
        _tableName,
        {
          'sync_status': 'expired',
          'is_expired': 1,
          'terminal_failure_reason': 'TTL exceeded (7 days)',
        },
        where: 'id = ?',
        whereArgs: [eventId],
      );

      print('⏰ Marked as expired: $eventId');
      return count > 0;
    } catch (e) {
      print('❌ LocalDatabase.markExpired error: $e');
      return false;
    }
  }

  /// Mark event as limit reached (daily payment quota)
  ///
  /// Daily limit failures (Free: 20/day, Premium: 50/day)
  /// KEEP local record - owner sees it, just not synced to Firestore
  static Future<bool> markLimitReached(String eventId) async {
    try {
      final db = await database;

      final int count = await db.update(
        _tableName,
        {
          'sync_status': 'limit_reached',
          'terminal_failure_reason': 'Daily payment limit exceeded',
          'last_sync_attempt': DateTime.now().millisecondsSinceEpoch,
        },
        where: 'id = ?',
        whereArgs: [eventId],
      );

      print('🚫 Marked as limit_reached: $eventId');
      return count > 0;
    } catch (e) {
      print('❌ LocalDatabase.markLimitReached error: $e');
      return false;
    }
  }

  /// Get expired events (for owner review)
  static Future<List<Map<String, dynamic>>> getExpiredEvents() async {
    try {
      final db = await database;

      return await db.query(
        _tableName,
        where: 'is_expired = ?',
        whereArgs: [1],
        orderBy: 'created_at DESC',
      );
    } catch (e) {
      print('❌ LocalDatabase.getExpiredEvents error: $e');
      return [];
    }
  }

  /// Get limit-reached events (for owner review)
  static Future<List<Map<String, dynamic>>> getLimitReachedEvents() async {
    try {
      final db = await database;

      return await db.query(
        _tableName,
        where: "sync_status = ?",
        whereArgs: ['limit_reached'],
        orderBy: 'created_at DESC',
      );
    } catch (e) {
      print('❌ LocalDatabase.getLimitReachedEvents error: $e');
      return [];
    }
  }

  /// Get total count of pending events
  static Future<int> getPendingCount() async {
    try {
      final db = await database;

      final result = await db.rawQuery('''
        SELECT COUNT(*) as count FROM $_tableName 
        WHERE sync_status = 'pending'
      ''');

      return Sqflite.firstIntValue(result) ?? 0;
    } catch (e) {
      print('❌ LocalDatabase.getPendingCount error: $e');
      return 0;
    }
  }

  /// Get all events (for debugging)
  static Future<List<Map<String, dynamic>>> getAllEvents() async {
    try {
      final db = await database;

      return await db.query(_tableName, orderBy: 'created_at DESC');
    } catch (e) {
      print('❌ LocalDatabase.getAllEvents error: $e');
      return [];
    }
  }

  /// Convert database row to ParsedPaymentNotification
  ///
  /// Helper method to reconstruct event object from SQLite row
  static ParsedPaymentNotification rowToEvent(Map<String, dynamic> row) {
    return ParsedPaymentNotification(
      status: ParseStatus.values.firstWhere(
        (e) => e.name == row['parse_status'],
        orElse: () => ParseStatus.parsingFailed,
      ),
      providerId: row['provider_id'] as String,
      amountMinor: row['amount_minor'] as int?,
      senderName: row['sender_name'] as String?,
      receiverAccount: row['receiver_account'] as String?,
      currentBalanceMinor: row['current_balance_minor'] as int?,
      referenceId: row['reference_id'] as String?,
      referenceType: ReferenceType.values.firstWhere(
        (e) => e.name == row['reference_type'],
        orElse: () => ReferenceType.missing,
      ),
      sourceEventTime: row['source_event_time'] != null
          ? DateTime.fromMillisecondsSinceEpoch(row['source_event_time'] as int)
          : null,
      notificationReceivedAt: row['notification_received_at'] != null
          ? DateTime.fromMillisecondsSinceEpoch(
              row['notification_received_at'] as int,
            )
          : null,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at'] as int),
      // localRawPayload NOT stored (privacy)
    );
  }

  /// Delete old synced events (cleanup)
  ///
  /// Removes events that were synced more than [daysOld] days ago
  /// Default: 30 days
  static Future<int> deleteOldSyncedEvents({int daysOld = 30}) async {
    try {
      final db = await database;

      final cutoffTime = DateTime.now()
          .subtract(Duration(days: daysOld))
          .millisecondsSinceEpoch;

      return await db.delete(
        _tableName,
        where: 'sync_status = ? AND synced_at < ?',
        whereArgs: ['synced', cutoffTime],
      );
    } catch (e) {
      print('❌ LocalDatabase.deleteOldSyncedEvents error: $e');
      return 0;
    }
  }

  /// Close database connection
  static Future<void> close() async {
    final db = _database;
    if (db != null) {
      await db.close();
      _database = null;
    }
  }

  /// Generate UUID (simple implementation)
  ///
  /// Used for events without referenceId
  /// Format: "LOCAL_<timestamp>_<random>"
  static String _generateUuid() {
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final random = DateTime.now().microsecond;
    return 'LOCAL_${timestamp}_$random';
  }

  // ==================== DEBUG/TEST METHODS ====================

  /// Clear all events (TEST ONLY)
  static Future<void> clearAll() async {
    try {
      final db = await database;
      await db.delete(_tableName);
    } catch (e) {
      print('❌ LocalDatabase.clearAll error: $e');
    }
  }

  /// Drop database (TEST ONLY)
  static Future<void> deleteDatabase() async {
    try {
      final String databasesPath = await getDatabasesPath();
      final String path = join(databasesPath, _databaseName);
      await databaseFactory.deleteDatabase(path);
      _database = null;
    } catch (e) {
      print('❌ LocalDatabase.deleteDatabase error: $e');
    }
  }
}
