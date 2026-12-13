import 'dart:convert';
import '../../core/models/erp_models.dart';

class LegacyJsonImporter {
  LegacyJsonImporter._();

  static bool validateRawDatabaseMap(dynamic raw) {
    if (raw is! Map) return false;
    return raw['users'] is List &&
        raw['settings'] is Map &&
        raw['ledgers'] is List &&
        raw['accounts'] is List &&
        raw['vouchers'] is List;
  }

  static ErpDatabaseState parseAndMigrateJson(String jsonText) {
    final decoded = jsonDecode(jsonText);
    if (!validateRawDatabaseMap(decoded)) {
      throw const FormatException(
        'Invalid LedgR backup JSON: missing required ledgers, accounts, or vouchers arrays.',
      );
    }
    final state = ErpDatabaseState.fromJson(Map<String, dynamic>.from(decoded as Map));
    return state.copyWith(schemaVersion: ErpDatabaseState.currentSchemaVersion);
  }
}
