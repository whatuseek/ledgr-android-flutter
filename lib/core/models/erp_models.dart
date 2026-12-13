import 'dart:convert';

enum UserRole { admin, viewer }

enum CurrencyCode { THB, USD, EUR, SGD, JPY }

enum AccountGroup { Cash, Bank, Asset, Liability, Equity, Income, Expense }

enum VoucherType { Payment, Receipt, Contra, Journal }

enum VoucherStatus { Active, Reversed, Reversal }

enum WorkspaceView { ledger, trialBalance, dayBook }

enum PeriodPreset { today, thisWeek, thisMonth, lastMonth, fy, all }

enum BalanceSide { Dr, Cr }

enum SyncDeviceRole { desktop, android }

extension EnumJsonHelpers on String {
  UserRole toUserRole() =>
      this == 'viewer' ? UserRole.viewer : UserRole.admin;

  CurrencyCode toCurrencyCode() {
    switch (toUpperCase()) {
      case 'USD':
        return CurrencyCode.USD;
      case 'EUR':
        return CurrencyCode.EUR;
      case 'SGD':
        return CurrencyCode.SGD;
      case 'JPY':
        return CurrencyCode.JPY;
      case 'THB':
      default:
        return CurrencyCode.THB;
    }
  }

  AccountGroup toAccountGroup() {
    for (final g in AccountGroup.values) {
      if (g.name.toLowerCase() == toLowerCase()) return g;
    }
    return AccountGroup.Asset;
  }

  VoucherType toVoucherType() {
    for (final t in VoucherType.values) {
      if (t.name.toLowerCase() == toLowerCase()) return t;
    }
    return VoucherType.Payment;
  }

  VoucherStatus toVoucherStatus() {
    for (final s in VoucherStatus.values) {
      if (s.name.toLowerCase() == toLowerCase()) return s;
    }
    return VoucherStatus.Active;
  }

  BalanceSide toBalanceSide() => this == 'Cr' ? BalanceSide.Cr : BalanceSide.Dr;

  SyncDeviceRole toSyncDeviceRole() =>
      this == 'desktop' ? SyncDeviceRole.desktop : SyncDeviceRole.android;
}

extension WorkspaceViewWire on WorkspaceView {
  String get wireName {
    switch (this) {
      case WorkspaceView.ledger:
        return 'ledger';
      case WorkspaceView.trialBalance:
        return 'trial-balance';
      case WorkspaceView.dayBook:
        return 'day-book';
    }
  }
}

class UserAccount {
  final String username;
  final String displayName;
  final UserRole role;
  final String pin;

  const UserAccount({
    required this.username,
    required this.displayName,
    required this.role,
    required this.pin,
  });

  UserAccount copyWith({
    String? username,
    String? displayName,
    UserRole? role,
    String? pin,
  }) {
    return UserAccount(
      username: username ?? this.username,
      displayName: displayName ?? this.displayName,
      role: role ?? this.role,
      pin: pin ?? this.pin,
    );
  }

  factory UserAccount.fromJson(Map<String, dynamic> json) => UserAccount(
        username: (json['username'] ?? '').toString(),
        displayName: (json['displayName'] ?? '').toString(),
        role: (json['role'] ?? 'admin').toString().toUserRole(),
        pin: (json['pin'] ?? '1234').toString(),
      );

  Map<String, dynamic> toJson() => {
        'username': username,
        'displayName': displayName,
        'role': role.name,
        'pin': pin,
      };
}

class Ledger {
  final String id;
  final int index;
  final String name;
  final String description;
  final CurrencyCode baseCurrency;
  final bool isPrimary;
  final String createdAt;
  final String updatedAt;

  const Ledger({
    required this.id,
    required this.index,
    required this.name,
    required this.description,
    required this.baseCurrency,
    required this.isPrimary,
    required this.createdAt,
    required this.updatedAt,
  });

  Ledger copyWith({
    String? id,
    int? index,
    String? name,
    String? description,
    CurrencyCode? baseCurrency,
    bool? isPrimary,
    String? createdAt,
    String? updatedAt,
  }) {
    return Ledger(
      id: id ?? this.id,
      index: index ?? this.index,
      name: name ?? this.name,
      description: description ?? this.description,
      baseCurrency: baseCurrency ?? this.baseCurrency,
      isPrimary: isPrimary ?? this.isPrimary,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory Ledger.fromJson(Map<String, dynamic> json) => Ledger(
        id: (json['id'] ?? '').toString(),
        index: (json['index'] is num) ? (json['index'] as num).toInt() : 1,
        name: (json['name'] ?? '').toString(),
        description: (json['description'] ?? '').toString(),
        baseCurrency: (json['baseCurrency'] ?? 'THB').toString().toCurrencyCode(),
        isPrimary: json['isPrimary'] == true || json['isPrimary'] == 1,
        createdAt: (json['createdAt'] ?? '').toString(),
        updatedAt: (json['updatedAt'] ?? json['createdAt'] ?? '').toString(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'index': index,
        'name': name,
        'description': description,
        'baseCurrency': baseCurrency.name,
        'isPrimary': isPrimary,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };
}

class Account {
  final String id;
  final String ledgerId;
  final String code;
  final String name;
  final AccountGroup group;
  final CurrencyCode currency;
  final double openingBalance; // Always >= 0
  final BalanceSide openingType;
  final bool isActive;
  final String createdAt;
  final String? updatedAt;

  const Account({
    required this.id,
    required this.ledgerId,
    required this.code,
    required this.name,
    required this.group,
    required this.currency,
    required this.openingBalance,
    required this.openingType,
    required this.isActive,
    required this.createdAt,
    this.updatedAt,
  });

  Account copyWith({
    String? id,
    String? ledgerId,
    String? code,
    String? name,
    AccountGroup? group,
    CurrencyCode? currency,
    double? openingBalance,
    BalanceSide? openingType,
    bool? isActive,
    String? createdAt,
    String? updatedAt,
  }) {
    return Account(
      id: id ?? this.id,
      ledgerId: ledgerId ?? this.ledgerId,
      code: code ?? this.code,
      name: name ?? this.name,
      group: group ?? this.group,
      currency: currency ?? this.currency,
      openingBalance: openingBalance ?? this.openingBalance,
      openingType: openingType ?? this.openingType,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory Account.fromJson(Map<String, dynamic> json) => Account(
        id: (json['id'] ?? '').toString(),
        ledgerId: (json['ledgerId'] ?? '').toString(),
        code: (json['code'] ?? '').toString(),
        name: (json['name'] ?? '').toString(),
        group: (json['group'] ?? 'Asset').toString().toAccountGroup(),
        currency: (json['currency'] ?? 'THB').toString().toCurrencyCode(),
        openingBalance:
            (json['openingBalance'] is num) ? (json['openingBalance'] as num).toDouble().abs() : 0.0,
        openingType: (json['openingType'] ?? 'Dr').toString().toBalanceSide(),
        isActive: json['isActive'] != false && json['isActive'] != 0,
        createdAt: (json['createdAt'] ?? '').toString(),
        updatedAt: json['updatedAt']?.toString(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'ledgerId': ledgerId,
        'code': code,
        'name': name,
        'group': group.name,
        'currency': currency.name,
        'openingBalance': openingBalance,
        'openingType': openingType.name,
        'isActive': isActive,
        'createdAt': createdAt,
        if (updatedAt != null) 'updatedAt': updatedAt,
      };
}

class Voucher {
  final String id;
  final String ledgerId;
  final String voucherNo;
  final String date; // YYYY-MM-DD
  final VoucherType type;
  final String accountId;
  final String narration;
  final CurrencyCode currency;
  final double exchangeRate;
  final double debit;
  final double credit;
  final double baseDebit;
  final double baseCredit;
  final String? attachmentUrl;
  final VoucherStatus status;
  final String? reversedByVoucherId;
  final String? reversedByVoucherNo;
  final String? reversalOfVoucherId;
  final String? reversalOfVoucherNo;
  final String createdBy;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;
  final String? deletedBy;

  const Voucher({
    required this.id,
    required this.ledgerId,
    required this.voucherNo,
    required this.date,
    required this.type,
    required this.accountId,
    required this.narration,
    required this.currency,
    required this.exchangeRate,
    required this.debit,
    required this.credit,
    required this.baseDebit,
    required this.baseCredit,
    this.attachmentUrl,
    this.status = VoucherStatus.Active,
    this.reversedByVoucherId,
    this.reversedByVoucherNo,
    this.reversalOfVoucherId,
    this.reversalOfVoucherNo,
    required this.createdBy,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.deletedBy,
  });

  bool get isDeleted => deletedAt != null && deletedAt!.isNotEmpty;

  Voucher copyWith({
    String? id,
    String? ledgerId,
    String? voucherNo,
    String? date,
    VoucherType? type,
    String? accountId,
    String? narration,
    CurrencyCode? currency,
    double? exchangeRate,
    double? debit,
    double? credit,
    double? baseDebit,
    double? baseCredit,
    String? attachmentUrl,
    bool clearAttachmentUrl = false,
    VoucherStatus? status,
    String? reversedByVoucherId,
    String? reversedByVoucherNo,
    String? reversalOfVoucherId,
    String? reversalOfVoucherNo,
    String? createdBy,
    String? createdAt,
    String? updatedAt,
    String? deletedAt,
    bool clearDeletedAt = false,
    String? deletedBy,
    bool clearDeletedBy = false,
  }) {
    return Voucher(
      id: id ?? this.id,
      ledgerId: ledgerId ?? this.ledgerId,
      voucherNo: voucherNo ?? this.voucherNo,
      date: date ?? this.date,
      type: type ?? this.type,
      accountId: accountId ?? this.accountId,
      narration: narration ?? this.narration,
      currency: currency ?? this.currency,
      exchangeRate: exchangeRate ?? this.exchangeRate,
      debit: debit ?? this.debit,
      credit: credit ?? this.credit,
      baseDebit: baseDebit ?? this.baseDebit,
      baseCredit: baseCredit ?? this.baseCredit,
      attachmentUrl: clearAttachmentUrl ? null : (attachmentUrl ?? this.attachmentUrl),
      status: status ?? this.status,
      reversedByVoucherId: reversedByVoucherId ?? this.reversedByVoucherId,
      reversedByVoucherNo: reversedByVoucherNo ?? this.reversedByVoucherNo,
      reversalOfVoucherId: reversalOfVoucherId ?? this.reversalOfVoucherId,
      reversalOfVoucherNo: reversalOfVoucherNo ?? this.reversalOfVoucherNo,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      deletedBy: clearDeletedBy ? null : (deletedBy ?? this.deletedBy),
    );
  }

  factory Voucher.fromJson(Map<String, dynamic> json) => Voucher(
        id: (json['id'] ?? '').toString(),
        ledgerId: (json['ledgerId'] ?? '').toString(),
        voucherNo: (json['voucherNo'] ?? '').toString(),
        date: (json['date'] ?? '').toString(),
        type: (json['type'] ?? 'Payment').toString().toVoucherType(),
        accountId: (json['accountId'] ?? '').toString(),
        narration: (json['narration'] ?? '').toString(),
        currency: (json['currency'] ?? 'THB').toString().toCurrencyCode(),
        exchangeRate: (json['exchangeRate'] is num) ? (json['exchangeRate'] as num).toDouble() : 1.0,
        debit: (json['debit'] is num) ? (json['debit'] as num).toDouble() : 0.0,
        credit: (json['credit'] is num) ? (json['credit'] as num).toDouble() : 0.0,
        baseDebit: (json['baseDebit'] is num) ? (json['baseDebit'] as num).toDouble() : 0.0,
        baseCredit: (json['baseCredit'] is num) ? (json['baseCredit'] as num).toDouble() : 0.0,
        attachmentUrl: json['attachmentUrl']?.toString(),
        status: (json['status'] ?? 'Active').toString().toVoucherStatus(),
        reversedByVoucherId: json['reversedByVoucherId']?.toString(),
        reversedByVoucherNo: json['reversedByVoucherNo']?.toString(),
        reversalOfVoucherId: json['reversalOfVoucherId']?.toString(),
        reversalOfVoucherNo: json['reversalOfVoucherNo']?.toString(),
        createdBy: (json['createdBy'] ?? 'admin').toString(),
        createdAt: (json['createdAt'] ?? '').toString(),
        updatedAt: (json['updatedAt'] ?? json['createdAt'] ?? '').toString(),
        deletedAt: json['deletedAt']?.toString(),
        deletedBy: json['deletedBy']?.toString(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'ledgerId': ledgerId,
        'voucherNo': voucherNo,
        'date': date,
        'type': type.name,
        'accountId': accountId,
        'narration': narration,
        'currency': currency.name,
        'exchangeRate': exchangeRate,
        'debit': debit,
        'credit': credit,
        'baseDebit': baseDebit,
        'baseCredit': baseCredit,
        if (attachmentUrl != null && attachmentUrl!.isNotEmpty) 'attachmentUrl': attachmentUrl,
        'status': status.name,
        if (reversedByVoucherId != null) 'reversedByVoucherId': reversedByVoucherId,
        if (reversedByVoucherNo != null) 'reversedByVoucherNo': reversedByVoucherNo,
        if (reversalOfVoucherId != null) 'reversalOfVoucherId': reversalOfVoucherId,
        if (reversalOfVoucherNo != null) 'reversalOfVoucherNo': reversalOfVoucherNo,
        'createdBy': createdBy,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
        if (deletedAt != null) 'deletedAt': deletedAt,
        if (deletedBy != null) 'deletedBy': deletedBy,
      };
}

class AuditLogEntry {
  final String id;
  final String timestamp;
  final String username;
  final UserRole role;
  final String action;
  final String entityType; // Auth | Ledger | Account | Voucher | Settings | System
  final String entityId;
  final String? ledgerId;
  final String summary;
  final Map<String, dynamic>? before;
  final Map<String, dynamic>? after;

  const AuditLogEntry({
    required this.id,
    required this.timestamp,
    required this.username,
    required this.role,
    required this.action,
    required this.entityType,
    required this.entityId,
    this.ledgerId,
    required this.summary,
    this.before,
    this.after,
  });

  factory AuditLogEntry.fromJson(Map<String, dynamic> json) => AuditLogEntry(
        id: (json['id'] ?? '').toString(),
        timestamp: (json['timestamp'] ?? '').toString(),
        username: (json['username'] ?? '').toString(),
        role: (json['role'] ?? 'admin').toString().toUserRole(),
        action: (json['action'] ?? 'SYSTEM').toString(),
        entityType: (json['entityType'] ?? 'System').toString(),
        entityId: (json['entityId'] ?? '').toString(),
        ledgerId: json['ledgerId']?.toString(),
        summary: (json['summary'] ?? '').toString(),
        before: json['before'] is Map ? Map<String, dynamic>.from(json['before'] as Map) : null,
        after: json['after'] is Map ? Map<String, dynamic>.from(json['after'] as Map) : null,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'timestamp': timestamp,
        'username': username,
        'role': role.name,
        'action': action,
        'entityType': entityType,
        'entityId': entityId,
        if (ledgerId != null) 'ledgerId': ledgerId,
        'summary': summary,
        if (before != null) 'before': before,
        if (after != null) 'after': after,
      };
}

class SyncConfig {
  final String provider; // 'local' | 'apps-script' | 'rest'
  final String appsScriptUrl;
  final String restEndpointUrl;
  final String restAuthToken;
  final String? lastSyncedAt;

  const SyncConfig({
    this.provider = 'local',
    this.appsScriptUrl = '',
    this.restEndpointUrl = '',
    this.restAuthToken = '',
    this.lastSyncedAt,
  });

  SyncConfig copyWith({
    String? provider,
    String? appsScriptUrl,
    String? restEndpointUrl,
    String? restAuthToken,
    String? lastSyncedAt,
  }) =>
      SyncConfig(
        provider: provider ?? this.provider,
        appsScriptUrl: appsScriptUrl ?? this.appsScriptUrl,
        restEndpointUrl: restEndpointUrl ?? this.restEndpointUrl,
        restAuthToken: restAuthToken ?? this.restAuthToken,
        lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      );

  factory SyncConfig.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const SyncConfig();
    return SyncConfig(
      provider: (json['provider'] ?? 'local').toString(),
      appsScriptUrl: (json['appsScriptUrl'] ?? '').toString(),
      restEndpointUrl: (json['restEndpointUrl'] ?? '').toString(),
      restAuthToken: (json['restAuthToken'] ?? '').toString(),
      lastSyncedAt: json['lastSyncedAt']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'provider': provider,
        'appsScriptUrl': appsScriptUrl,
        'restEndpointUrl': restEndpointUrl,
        'restAuthToken': restAuthToken,
        if (lastSyncedAt != null) 'lastSyncedAt': lastSyncedAt,
      };
}

class GmailSyncConfig {
  final bool enabled;
  final String webAppUrl;
  final String secretKey;
  final SyncDeviceRole deviceRole;
  final String deviceId;
  final bool autoSync;
  final bool autoShred;
  final String? lastSyncedAt;
  final String? lastSyncSummary;

  const GmailSyncConfig({
    this.enabled = false,
    this.webAppUrl = '',
    this.secretKey = '',
    this.deviceRole = SyncDeviceRole.android,
    required this.deviceId,
    this.autoSync = true,
    this.autoShred = true,
    this.lastSyncedAt,
    this.lastSyncSummary,
  });

  GmailSyncConfig copyWith({
    bool? enabled,
    String? webAppUrl,
    String? secretKey,
    SyncDeviceRole? deviceRole,
    String? deviceId,
    bool? autoSync,
    bool? autoShred,
    String? lastSyncedAt,
    String? lastSyncSummary,
  }) =>
      GmailSyncConfig(
        enabled: enabled ?? this.enabled,
        webAppUrl: webAppUrl ?? this.webAppUrl,
        secretKey: secretKey ?? this.secretKey,
        deviceRole: deviceRole ?? this.deviceRole,
        deviceId: deviceId ?? this.deviceId,
        autoSync: autoSync ?? this.autoSync,
        autoShred: autoShred ?? this.autoShred,
        lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
        lastSyncSummary: lastSyncSummary ?? this.lastSyncSummary,
      );

  factory GmailSyncConfig.fromJson(Map<String, dynamic> json) => GmailSyncConfig(
        enabled: json['enabled'] == true,
        webAppUrl: (json['webAppUrl'] ?? '').toString(),
        secretKey: (json['secretKey'] ?? '').toString(),
        deviceRole: (json['deviceRole'] ?? 'android').toString().toSyncDeviceRole(),
        deviceId: (json['deviceId'] ?? 'dev-android').toString(),
        autoSync: json['autoSync'] != false,
        autoShred: json['autoShred'] != false,
        lastSyncedAt: json['lastSyncedAt']?.toString(),
        lastSyncSummary: json['lastSyncSummary']?.toString(),
      );

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'webAppUrl': webAppUrl,
        'secretKey': secretKey,
        'deviceRole': deviceRole.name,
        'deviceId': deviceId,
        'autoSync': autoSync,
        'autoShred': autoShred,
        if (lastSyncedAt != null) 'lastSyncedAt': lastSyncedAt,
        if (lastSyncSummary != null) 'lastSyncSummary': lastSyncSummary,
      };
}

class UpdateChannelConfig {
  final bool enabled;
  final String updateUrl;
  final bool autoCheck;
  final String? lastCheckedAt;

  const UpdateChannelConfig({
    this.enabled = false,
    this.updateUrl = '',
    this.autoCheck = true,
    this.lastCheckedAt,
  });

  factory UpdateChannelConfig.fromJson(Map<String, dynamic> json) => UpdateChannelConfig(
        enabled: json['enabled'] == true,
        updateUrl: (json['updateUrl'] ?? '').toString(),
        autoCheck: json['autoCheck'] != false,
        lastCheckedAt: json['lastCheckedAt']?.toString(),
      );

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'updateUrl': updateUrl,
        'autoCheck': autoCheck,
        if (lastCheckedAt != null) 'lastCheckedAt': lastCheckedAt,
      };
}

class ErpSettings {
  final String companyName;
  final CurrencyCode baseCurrency;
  final Map<CurrencyCode, double> defaultRates;
  final String periodLockDate; // YYYY-MM-DD or ''
  final String theme; // 'light' | 'dark'
  final SyncConfig sync;
  final GmailSyncConfig? gmailSync;
  final UpdateChannelConfig? updateChannel;
  final List<String> customNarrationPresets;
  final String? settingsUpdatedAt;

  const ErpSettings({
    required this.companyName,
    required this.baseCurrency,
    required this.defaultRates,
    required this.periodLockDate,
    required this.theme,
    required this.sync,
    this.gmailSync,
    this.updateChannel,
    this.customNarrationPresets = const [],
    this.settingsUpdatedAt,
  });

  bool get isDark => theme == 'dark';

  ErpSettings copyWith({
    String? companyName,
    CurrencyCode? baseCurrency,
    Map<CurrencyCode, double>? defaultRates,
    String? periodLockDate,
    String? theme,
    SyncConfig? sync,
    GmailSyncConfig? gmailSync,
    bool clearGmailSync = false,
    UpdateChannelConfig? updateChannel,
    List<String>? customNarrationPresets,
    String? settingsUpdatedAt,
  }) =>
      ErpSettings(
        companyName: companyName ?? this.companyName,
        baseCurrency: baseCurrency ?? this.baseCurrency,
        defaultRates: defaultRates ?? this.defaultRates,
        periodLockDate: periodLockDate ?? this.periodLockDate,
        theme: theme ?? this.theme,
        sync: sync ?? this.sync,
        gmailSync: clearGmailSync ? null : (gmailSync ?? this.gmailSync),
        updateChannel: updateChannel ?? this.updateChannel,
        customNarrationPresets: customNarrationPresets ?? this.customNarrationPresets,
        settingsUpdatedAt: settingsUpdatedAt ?? this.settingsUpdatedAt,
      );

  factory ErpSettings.fromJson(Map<String, dynamic> json) {
    final rawRates = (json['defaultRates'] is Map)
        ? Map<String, dynamic>.from(json['defaultRates'] as Map)
        : <String, dynamic>{};
    final rates = <CurrencyCode, double>{
      CurrencyCode.THB: (rawRates['THB'] is num) ? (rawRates['THB'] as num).toDouble() : 1.0,
      CurrencyCode.USD: (rawRates['USD'] is num) ? (rawRates['USD'] as num).toDouble() : 34.5,
      CurrencyCode.EUR: (rawRates['EUR'] is num) ? (rawRates['EUR'] as num).toDouble() : 37.2,
      CurrencyCode.SGD: (rawRates['SGD'] is num) ? (rawRates['SGD'] as num).toDouble() : 25.8,
      CurrencyCode.JPY: (rawRates['JPY'] is num) ? (rawRates['JPY'] as num).toDouble() : 0.23,
    };

    return ErpSettings(
      companyName: (json['companyName'] ?? 'LedgR Enterprise').toString(),
      baseCurrency: (json['baseCurrency'] ?? 'THB').toString().toCurrencyCode(),
      defaultRates: rates,
      periodLockDate: (json['periodLockDate'] ?? '').toString(),
      theme: json['theme'] == 'dark' ? 'dark' : 'light',
      sync: SyncConfig.fromJson(
        json['sync'] is Map ? Map<String, dynamic>.from(json['sync'] as Map) : null,
      ),
      gmailSync: json['gmailSync'] is Map
          ? GmailSyncConfig.fromJson(Map<String, dynamic>.from(json['gmailSync'] as Map))
          : null,
      updateChannel: json['updateChannel'] is Map
          ? UpdateChannelConfig.fromJson(
              Map<String, dynamic>.from(json['updateChannel'] as Map),
            )
          : null,
      customNarrationPresets: json['customNarrationPresets'] is List
          ? (json['customNarrationPresets'] as List).map((e) => e.toString()).toList()
          : const [],
      settingsUpdatedAt: json['settingsUpdatedAt']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'companyName': companyName,
        'baseCurrency': baseCurrency.name,
        'defaultRates': {
          for (final e in defaultRates.entries) e.key.name: e.value,
        },
        'periodLockDate': periodLockDate,
        'theme': theme,
        'sync': sync.toJson(),
        if (gmailSync != null) 'gmailSync': gmailSync!.toJson(),
        if (updateChannel != null) 'updateChannel': updateChannel!.toJson(),
        'customNarrationPresets': customNarrationPresets,
        if (settingsUpdatedAt != null) 'settingsUpdatedAt': settingsUpdatedAt,
      };
}

class SyncTombstones {
  final Map<String, String> ledgers;
  final Map<String, String> accounts;
  final Map<String, String> vouchers;
  final String? epochAt;

  const SyncTombstones({
    this.ledgers = const {},
    this.accounts = const {},
    this.vouchers = const {},
    this.epochAt,
  });

  SyncTombstones copyWith({
    Map<String, String>? ledgers,
    Map<String, String>? accounts,
    Map<String, String>? vouchers,
    String? epochAt,
  }) =>
      SyncTombstones(
        ledgers: ledgers ?? this.ledgers,
        accounts: accounts ?? this.accounts,
        vouchers: vouchers ?? this.vouchers,
        epochAt: epochAt ?? this.epochAt,
      );

  factory SyncTombstones.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const SyncTombstones();
    Map<String, String> mapStr(dynamic raw) {
      if (raw is! Map) return {};
      return raw.map((k, v) => MapEntry(k.toString(), v.toString()));
    }

    return SyncTombstones(
      ledgers: mapStr(json['ledgers']),
      accounts: mapStr(json['accounts']),
      vouchers: mapStr(json['vouchers']),
      epochAt: json['epochAt']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'ledgers': ledgers,
        'accounts': accounts,
        'vouchers': vouchers,
        if (epochAt != null) 'epochAt': epochAt,
      };
}

class SyncDuplicateGroup {
  final String pairKey;
  final String fingerprint;
  final String ledgerId;
  final String ledgerName;
  final String accountId;
  final String accountLabel;
  final String date;
  final VoucherType type;
  final CurrencyCode currency;
  final double debit;
  final double credit;
  final String narration;
  final List<Voucher> vouchers;

  const SyncDuplicateGroup({
    required this.pairKey,
    required this.fingerprint,
    required this.ledgerId,
    required this.ledgerName,
    required this.accountId,
    required this.accountLabel,
    required this.date,
    required this.type,
    required this.currency,
    required this.debit,
    required this.credit,
    required this.narration,
    required this.vouchers,
  });
}

class ErpDatabaseState {
  static const int currentSchemaVersion = 5;

  final int schemaVersion;
  final List<UserAccount> users;
  final ErpSettings settings;
  final List<Ledger> ledgers;
  final List<Account> accounts;
  final List<Voucher> vouchers;
  final List<AuditLogEntry> auditLogs;
  final SyncTombstones? syncTombstones;

  const ErpDatabaseState({
    this.schemaVersion = currentSchemaVersion,
    required this.users,
    required this.settings,
    required this.ledgers,
    required this.accounts,
    required this.vouchers,
    required this.auditLogs,
    this.syncTombstones,
  });

  ErpDatabaseState copyWith({
    int? schemaVersion,
    List<UserAccount>? users,
    ErpSettings? settings,
    List<Ledger>? ledgers,
    List<Account>? accounts,
    List<Voucher>? vouchers,
    List<AuditLogEntry>? auditLogs,
    SyncTombstones? syncTombstones,
  }) =>
      ErpDatabaseState(
        schemaVersion: schemaVersion ?? this.schemaVersion,
        users: users ?? this.users,
        settings: settings ?? this.settings,
        ledgers: ledgers ?? this.ledgers,
        accounts: accounts ?? this.accounts,
        vouchers: vouchers ?? this.vouchers,
        auditLogs: auditLogs ?? this.auditLogs,
        syncTombstones: syncTombstones ?? this.syncTombstones,
      );

  factory ErpDatabaseState.fromJson(Map<String, dynamic> json) => ErpDatabaseState(
        schemaVersion:
            (json['schemaVersion'] is num) ? (json['schemaVersion'] as num).toInt() : currentSchemaVersion,
        users: (json['users'] is List)
            ? (json['users'] as List)
                .map((e) => UserAccount.fromJson(Map<String, dynamic>.from(e as Map)))
                .toList()
            : const [],
        settings: ErpSettings.fromJson(
          json['settings'] is Map ? Map<String, dynamic>.from(json['settings'] as Map) : const {},
        ),
        ledgers: (json['ledgers'] is List)
            ? (json['ledgers'] as List)
                .map((e) => Ledger.fromJson(Map<String, dynamic>.from(e as Map)))
                .toList()
            : const [],
        accounts: (json['accounts'] is List)
            ? (json['accounts'] as List)
                .map((e) => Account.fromJson(Map<String, dynamic>.from(e as Map)))
                .toList()
            : const [],
        vouchers: (json['vouchers'] is List)
            ? (json['vouchers'] as List)
                .map((e) => Voucher.fromJson(Map<String, dynamic>.from(e as Map)))
                .toList()
            : const [],
        auditLogs: (json['auditLogs'] is List)
            ? (json['auditLogs'] as List)
                .map((e) => AuditLogEntry.fromJson(Map<String, dynamic>.from(e as Map)))
                .toList()
            : const [],
        syncTombstones: json['syncTombstones'] is Map
            ? SyncTombstones.fromJson(
                Map<String, dynamic>.from(json['syncTombstones'] as Map),
              )
            : null,
      );

  Map<String, dynamic> toJson() => {
        'schemaVersion': schemaVersion,
        'users': users.map((u) => u.toJson()).toList(),
        'settings': settings.toJson(),
        'ledgers': ledgers.map((l) => l.toJson()).toList(),
        'accounts': accounts.map((a) => a.toJson()).toList(),
        'vouchers': vouchers.map((v) => v.toJson()).toList(),
        'auditLogs': auditLogs.map((a) => a.toJson()).toList(),
        if (syncTombstones != null) 'syncTombstones': syncTombstones!.toJson(),
      };

  String toPrettyJson() => const JsonEncoder.withIndent('  ').convert(toJson());
}

class FilterState {
  final String accountId; // 'ALL' or account.id
  final String fromDate;
  final String toDate;
  final PeriodPreset preset;
  final String search;
  final String voucherType; // 'ALL' or VoucherType.name

  const FilterState({
    this.accountId = 'ALL',
    this.fromDate = '',
    this.toDate = '',
    this.preset = PeriodPreset.all,
    this.search = '',
    this.voucherType = 'ALL',
  });

  FilterState copyWith({
    String? accountId,
    String? fromDate,
    String? toDate,
    PeriodPreset? preset,
    String? search,
    String? voucherType,
  }) =>
      FilterState(
        accountId: accountId ?? this.accountId,
        fromDate: fromDate ?? this.fromDate,
        toDate: toDate ?? this.toDate,
        preset: preset ?? this.preset,
        search: search ?? this.search,
        voucherType: voucherType ?? this.voucherType,
      );
}

class LedgerSummary {
  final double closingBalance;
  final BalanceSide closingSide;
  final int entryCount;
  final int accountCount;
  final double totalBaseDebit;
  final double totalBaseCredit;

  const LedgerSummary({
    required this.closingBalance,
    required this.closingSide,
    required this.entryCount,
    required this.accountCount,
    required this.totalBaseDebit,
    required this.totalBaseCredit,
  });
}

class LedgerStatementRow {
  final Voucher voucher;
  final String accountName;
  final String accountCode;
  final AccountGroup accountGroup;
  final double runningBalance; // Signed (+Dr, -Cr)
  final BalanceSide runningSide;

  const LedgerStatementRow({
    required this.voucher,
    required this.accountName,
    required this.accountCode,
    required this.accountGroup,
    required this.runningBalance,
    required this.runningSide,
  });
}

class CurrencyExposureItem {
  final CurrencyCode currency;
  final double baseVolume;
  final int entryCount;
  final double sharePct;

  const CurrencyExposureItem({
    required this.currency,
    required this.baseVolume,
    required this.entryCount,
    required this.sharePct,
  });
}

class LedgerStatementResult {
  final double openingBalance; // Signed (+Dr, -Cr)
  final BalanceSide openingSide;
  final List<LedgerStatementRow> rows;
  final double periodBaseDebit;
  final double periodBaseCredit;
  final double closingBalance; // Signed (+Dr, -Cr)
  final BalanceSide closingSide;
  final List<CurrencyExposureItem> currencyExposure;

  const LedgerStatementResult({
    required this.openingBalance,
    required this.openingSide,
    required this.rows,
    required this.periodBaseDebit,
    required this.periodBaseCredit,
    required this.closingBalance,
    required this.closingSide,
    required this.currencyExposure,
  });
}

class TrialBalanceRow {
  final Account account;
  final double openingDr;
  final double openingCr;
  final double periodDr;
  final double periodCr;
  final double closingDr;
  final double closingCr;
  final double closingSigned;
  final int entryCount;

  const TrialBalanceRow({
    required this.account,
    required this.openingDr,
    required this.openingCr,
    required this.periodDr,
    required this.periodCr,
    required this.closingDr,
    required this.closingCr,
    required this.closingSigned,
    required this.entryCount,
  });
}

class TrialBalanceTotals {
  final double openingDr;
  final double openingCr;
  final double periodDr;
  final double periodCr;
  final double closingDr;
  final double closingCr;

  const TrialBalanceTotals({
    required this.openingDr,
    required this.openingCr,
    required this.periodDr,
    required this.periodCr,
    required this.closingDr,
    required this.closingCr,
  });
}

class TrialBalanceResult {
  final List<TrialBalanceRow> rows;
  final TrialBalanceTotals totals;

  const TrialBalanceResult({required this.rows, required this.totals});
}

class DayBookTypeBucket {
  final int count;
  final double baseDebit;
  final double baseCredit;

  const DayBookTypeBucket({
    this.count = 0,
    this.baseDebit = 0,
    this.baseCredit = 0,
  });
}

class DayBookRow {
  final Voucher voucher;
  final String accountName;
  final String accountCode;

  const DayBookRow({
    required this.voucher,
    required this.accountName,
    required this.accountCode,
  });
}

class DayBookSummary {
  final List<DayBookRow> rows;
  final Map<VoucherType, DayBookTypeBucket> byType;
  final double totalBaseDebit;
  final double totalBaseCredit;

  const DayBookSummary({
    required this.rows,
    required this.byType,
    required this.totalBaseDebit,
    required this.totalBaseCredit,
  });
}

class RollingBackupMeta {
  final String fileName;
  final String createdAt;
  final int sizeBytes;
  final String reason;
  final int? ledgerCount;
  final int? voucherCount;

  const RollingBackupMeta({
    required this.fileName,
    required this.createdAt,
    required this.sizeBytes,
    required this.reason,
    this.ledgerCount,
    this.voucherCount,
  });
}
