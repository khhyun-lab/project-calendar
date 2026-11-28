import 'package:shared_preferences/shared_preferences.dart';

import '../models/ledger_entry.dart';
import '../sync/cloud_sync.dart';

class LedgerOptionsStore {
  LedgerOptionsStore({this.key = 'aios.ledger_options.v1'});
  static final instance = LedgerOptionsStore();
  static const payments = ['카드', '현금', '계좌이체', '기타'];
  final String key;
  List<String> _expense = [], _income = [], _payments = [];
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _expense = prefs.getStringList('$key.expense') ?? [];
    _income = prefs.getStringList('$key.income') ?? [];
    _payments = prefs.getStringList('$key.payments') ?? [];
  }

  /// User-added options only; built-in ones are not stored.
  Map<String, List<String>> toJson() => {
    'expense': List.of(_expense),
    'income': List.of(_income),
    'payments': List.of(_payments),
  };

  static Map<String, List<String>> normalize(Map json) {
    List<String> list(String key) => [
      for (final v in (json[key] as List?) ?? const [])
        if (v is String && v.trim().isNotEmpty && v.trim().length <= 40)
          v.trim(),
    ];
    return {
      'expense': list('expense'),
      'income': list('income'),
      'payments': list('payments'),
    };
  }

  Future<void> replace(Map json) async {
    final values = normalize(json);
    final prefs = await SharedPreferences.getInstance();
    for (final e in values.entries) {
      if (!await prefs.setStringList('$key.${e.key}', e.value)) {
        throw StateError('항목을 저장하지 못했어요.');
      }
    }
    _expense = values['expense']!;
    _income = values['income']!;
    _payments = values['payments']!;
  }

  List<String> categories(LedgerKind kind) => {
    ...LedgerEntry.categories(kind),
    ...(kind == LedgerKind.expense ? _expense : _income),
  }.toList();
  List<String> get paymentMethods => {...payments, ..._payments}.toList();
  Future<String> add(String name, {LedgerKind? kind}) async {
    final value = name.trim();
    if (value.isEmpty || value.length > 40 || value.contains('\n')) {
      throw ArgumentError('1–40자로 입력해 주세요.');
    }
    final options = kind == null ? paymentMethods : categories(kind);
    for (final option in options) {
      if (option.toLowerCase() == value.toLowerCase()) return option;
    }
    final suffix = kind?.name ?? 'payments';
    final existing = kind == null
        ? _payments
        : kind == LedgerKind.expense
        ? _expense
        : _income;
    final updated = [...existing, value];
    final ok = await (await SharedPreferences.getInstance()).setStringList(
      '$key.$suffix',
      updated,
    );
    if (!ok) throw StateError('항목을 저장하지 못했어요. 다시 시도해 주세요.');
    if (kind == null) {
      _payments = updated;
    } else if (kind == LedgerKind.expense) {
      _expense = updated;
    } else {
      _income = updated;
    }
    LocalChanges.instance.bump();
    return value;
  }
}
