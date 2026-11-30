import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/shift_type.dart';
import '../../stores/schedule_store.dart';
import '../../widgets/app_glass.dart';
import '../../widgets/time_input.dart';
import 'shift_photo_parser.dart';
import '../../theme/app_style.dart';

class ShiftPhotoScreen extends StatefulWidget {
  const ShiftPhotoScreen({
    super.key,
    required this.store,
    required this.month,
    required this.types,
    this.readPhoto,
  });
  final ScheduleStore store;
  final DateTime month;
  final List<ShiftType> types;
  final Future<Map<Object?, Object?>?> Function()? readPhoto;
  @override
  State<ShiftPhotoScreen> createState() => _ShiftPhotoScreenState();
}

class _ShiftPhotoScreenState extends State<ShiftPhotoScreen> {
  static const channel = MethodChannel('aios/shift_photo');
  late DateTime month = widget.month;
  Uint8List? image;
  List<RosterWord> words = [];
  RosterWord? selected;
  List<RosterWord>? recognizedRow, validatedColumns;
  String? error;
  bool loading = false, saving = false;
  bool get busy => loading || saving;
  final mapping = <String, ShiftType>{};
  final overrides = <int, ShiftType?>{};
  late final List<ShiftType> types = [
    ...(widget.types.isEmpty ? ShiftType.initialTypes : widget.types),
    if (!widget.types.any((t) => t.id == 'evening'))
      const ShiftType(
        id: 'evening',
        name: '이브닝',
        startTime: TimeOfDay(hour: 14, minute: 0),
        endTime: TimeOfDay(hour: 22, minute: 0),
        colorIndex: 1,
      ),
  ];

  /// The user's name or employee number, kept so the next photo finds the
  /// same row without asking.
  static const nameKey = 'aios.roster.my_name.v1';
  final myName = TextEditingController();

  Future<void> _loadName() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getString(nameKey);
      if (saved != null && mounted && myName.text.isEmpty) myName.text = saved;
    } catch (_) {}
  }

  Future<void> _saveName() async {
    try {
      await (await SharedPreferences.getInstance()).setString(
        nameKey,
        myName.text.trim(),
      );
    } catch (_) {}
  }

  /// Picks the row of the saved name. Without one, or when it is not on the
  /// photo, the user chooses from the list as before.
  Future<void> findMyRow() async {
    final name = myName.text.trim();
    if (name.isEmpty || image == null || busy) return;
    final match = ShiftPhotoParser.findPerson(words, name);
    if (match == null) {
      setState(() => error = '사진에서 ‘$name’을(를) 찾지 못했어요. 아래에서 내 줄을 직접 골라 주세요.');
      return;
    }
    await selectPerson(match);
  }

  @override
  void dispose() {
    myName.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _loadName();
    for (final type in types) {
      mapping[type.name.toUpperCase()] = type;
      if (type.isOff) {
        for (final code in ['OFF', 'O', '휴', '휴무', '-']) {
          mapping[code] = type;
        }
      }
      if (type.id == 'day') mapping['D'] = type;
      if (type.id == 'night') mapping['N'] = type;
      if (type.id == 'evening') mapping['E'] = type;
    }
  }

  List<RosterCell> get cells => selected == null
      ? []
      : ShiftPhotoParser.parse(
          words,
          selected!,
          month,
          recognizedRow: recognizedRow,
          validatedColumns: validatedColumns,
        );
  ShiftType? resolve(RosterCell cell) => overrides.containsKey(cell.day)
      ? overrides[cell.day]
      : cell.uncertain
      ? null
      : mapping[cell.code];

  String timeText(ShiftType? type) {
    if (type == null) return '지정 필요';
    if (type.isOff) return type.name;
    String clock(TimeOfDay? value) => value == null
        ? ''
        : '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
    return '${type.name} ${clock(type.startTime)}–${clock(type.endTime)}';
  }

  Future<void> pick() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = widget.readPhoto != null
          ? await widget.readPhoto!()
          : await channel.invokeMapMethod<Object?, Object?>('pickAndRecognize');
      if (result == null || !mounted) return;
      final recognized = (result['words'] as List)
          .map((item) => RosterWord.fromMap(item as Map<Object?, Object?>))
          .toList();
      setState(() {
        words = recognized;
        image = result['image'] as Uint8List;
        selected = null;
        recognizedRow = null;
        validatedColumns = null;
        overrides.clear();
        if (ShiftPhotoParser.names(words).isEmpty) {
          error = '이름을 찾지 못했어요. 날짜와 이름이 보이는 선명한 표 사진을 선택해 주세요.';
        }
      });
    } on PlatformException catch (_) {
      if (mounted) {
        setState(() => error = '사진을 읽지 못했어요. 더 선명한 사진으로 다시 시도해 주세요.');
      }
    } on MissingPluginException {
      if (mounted) setState(() => error = '근무표 사진 인식은 현재 iPhone에서 지원해요.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
    if (mounted) await findMyRow();
  }

  Future<void> selectPerson(RosterWord person) async {
    setState(() {
      selected = person;
      recognizedRow = null;
      validatedColumns = null;
      overrides.clear();
      loading = true;
      error = null;
    });
    try {
      final known = ShiftPhotoParser.columns(words, person, month);
      if (known.length < 2 || image == null) return;
      final proposed = ShiftPhotoParser.proposedColumns(known);
      final dateResult = await channel.invokeListMethod<Object?>(
        'recognizeCells',
        {
          'image': image,
          'centerY': known.first.cy,
          'rowHeight': (known.first.height * 1.8).clamp(0.025, 0.25),
          'columns': boundaries(proposed),
        },
      );
      final byDay = {
        for (final column in known) int.parse(column.text): column,
      };
      for (final item in dateResult ?? []) {
        final word = RosterWord.fromMap(item as Map<Object?, Object?>);
        final number = int.tryParse(word.text);
        if (number == null) continue;
        final matching = proposed.where((p) => p.text == '$number');
        if (matching.isNotEmpty &&
            (matching.first.cx - word.cx).abs() < matching.first.width) {
          byDay[number] = word;
        }
      }
      final header = byDay.values.toList()
        ..sort((a, b) => a.cx.compareTo(b.cx));
      if (!mounted) return;
      validatedColumns = header;
      final columns = boundaries(header);
      final result = await channel.invokeListMethod<Object?>('recognizeCells', {
        'image': image,
        'centerY': person.cy,
        'rowHeight': (person.height * 1.8).clamp(0.025, 0.25),
        'columns': columns,
      });
      if (mounted) {
        setState(
          () => recognizedRow = (result ?? [])
              .map((item) => RosterWord.fromMap(item as Map<Object?, Object?>))
              .toList(),
        );
      }
    } on PlatformException {
      if (mounted) {
        setState(() => error = '칸별로 다시 읽지 못했어요. 각 날짜를 눌러 근무를 직접 확인해 주세요.');
      }
    } on MissingPluginException {
      if (mounted) {
        setState(() => error = '칸별 인식을 사용할 수 없어요. 각 날짜를 직접 확인해 주세요.');
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  List<Map<String, Object>> boundaries(List<RosterWord> header) {
    final columns = <Map<String, Object>>[];
    for (var i = 0; i < header.length; i++) {
      final left = i == 0
          ? header[i].cx - (header[1].cx - header[0].cx) / 2
          : (header[i - 1].cx + header[i].cx) / 2;
      final right = i == header.length - 1
          ? header[i].cx + (header[i].cx - header[i - 1].cx) / 2
          : (header[i].cx + header[i + 1].cx) / 2;
      columns.add({
        'left': left.clamp(0.0, 1.0),
        'right': right.clamp(0.0, 1.0),
        'day': int.parse(header[i].text),
      });
    }
    return columns;
  }

  Future<ShiftType?> editType(ShiftType? initial) =>
      showModalBottomSheet<ShiftType>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (ctx) => _CodeEditor(types: types, initial: initial),
      );
  Future<void> save() async {
    if (busy) return;
    final chosen = cells.where((cell) => resolve(cell) != null).toList();
    if (chosen.isEmpty) return;
    final replaced = widget.store.schedules
        .where(
          (s) =>
              s.isShift &&
              s.startTime.year == month.year &&
              s.startTime.month == month.month &&
              chosen.any((cell) => cell.day == s.startTime.day),
        )
        .length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('확인한 근무를 저장할까요?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${month.year}년 ${month.month}월 근무 ${chosen.length}개를 저장해요.\n'
                '${cells.length - chosen.length}개 칸은 제외돼요.'
                '${replaced > 0 ? '\n선택한 날짜의 기존 근무 $replaced개를 교체해요.' : ''}\n다른 날짜와 일반 일정은 유지돼요.',
              ),
              const SizedBox(height: 14),
              for (final cell in chosen)
                Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Text(
                    '${cell.day}일 · ${timeText(resolve(cell))}',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('저장'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      saving = true;
      error = null;
    });
    widget.store.replaceShiftsForDays(
      chosen
          .map(
            (cell) =>
                ShiftPhotoParser.schedule(month, cell.day, resolve(cell)!),
          )
          .toList(),
    );
    await widget.store.saved;
    if (!mounted) return;
    if (widget.store.persistenceError != null) {
      setState(() {
        saving = false;
        error = widget.store.persistenceError;
      });
    } else {
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final names = [
      ...ShiftPhotoParser.names(words),
      // A name found by matching may be two joined words, not in the list.
      if (selected case final s?
          when !ShiftPhotoParser.names(words).contains(s))
        s,
    ];
    final parsed = cells;
    final unresolved = parsed.where((cell) => resolve(cell) == null).length;
    return Scaffold(
      backgroundColor: AppBackdrop.backgroundColor,
      appBar: AppBar(title: const Text('근무표 사진 가져오기')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
        children: [
          const Text(
            '사진에서 내 근무만 골라요',
            style: TextStyle(fontSize: 25, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            '가로에 날짜, 세로에 이름이 있는 표를 지원해요. 사진은 기기에서 처리하며 서버로 보내지 않아요.',
            style: TextStyle(
              fontSize: 14,
              height: 1.5,
              color: AppColors.secondaryLabel,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey('roster-my-name'),
            controller: myName,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: '내 이름 또는 사번',
              hintText: '예: 김민지',
              helperText: '적어 두면 여러 사람이 있는 표에서도 내 줄만 찾아 읽어요.',
              filled: true,
              fillColor: AppColors.surface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.card),
                borderSide: BorderSide.none,
              ),
            ),
            onChanged: (_) => _saveName(),
            onSubmitted: (_) => findMyRow(),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            key: const ValueKey('roster-photo-pick'),
            onPressed: busy ? null : pick,
            icon: const Icon(CupertinoIcons.photo_on_rectangle),
            label: Text(
              loading
                  ? '사진을 읽고 있어요…'
                  : image == null
                  ? '근무표 사진 선택'
                  : '다른 사진 선택',
            ),
          ),
          if (loading)
            const Padding(
              padding: EdgeInsets.all(20),
              child: LinearProgressIndicator(),
            ),
          if (image != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(image!, height: 190, fit: BoxFit.contain),
              ),
            ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                error!,
                style: TextStyle(color: AppColors.destructive, height: 1.5),
              ),
            ),
          if (image != null) ...[
            AppContentSurface(
              child: Column(
                children: [
                  Row(
                    children: [
                      IconButton(
                        onPressed: busy
                            ? null
                            : () => setState(() {
                                month = DateTime(month.year, month.month - 1);
                                overrides.clear();
                              }),
                        icon: const Icon(CupertinoIcons.chevron_back),
                      ),
                      Expanded(
                        child: Text(
                          '${month.year}년 ${month.month}월',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      IconButton(
                        onPressed: busy
                            ? null
                            : () => setState(() {
                                month = DateTime(month.year, month.month + 1);
                                overrides.clear();
                              }),
                        icon: const Icon(CupertinoIcons.chevron_forward),
                      ),
                    ],
                  ),
                  DropdownButtonFormField<int>(
                    // Rebuilt when the row is picked for the user, not only by hand.
                    key: ValueKey(
                      'roster-person-${selected == null ? -1 : names.indexOf(selected!)}',
                    ),
                    initialValue: selected == null
                        ? null
                        : names.indexOf(selected!),
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: myName.text.trim().isEmpty
                          ? '내 이름 행 선택'
                          : '내 줄 (다르면 다시 골라 주세요)',
                    ),
                    items: [
                      for (var i = 0; i < names.length; i++)
                        DropdownMenuItem(
                          value: i,
                          child: Text(
                            '${names[i].text} · ${i + 1}번째 인식 항목',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: busy
                        ? null
                        : (i) {
                            if (i != null) selectPerson(names[i]);
                          },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            if (selected != null && parsed.isEmpty)
              const Text(
                '선택한 이름 위에서 날짜 행을 찾지 못했어요. 이름과 날짜가 같은 사진에 보이도록 선택해 주세요.',
              ),
            if (parsed.isNotEmpty) ...[
              const Text(
                '근무 기호와 시간을 확인하세요',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Text(
                '기호를 눌러 시간을 바꿀 수 있어요.',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: AppColors.secondaryLabel,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final code
                      in parsed
                          .map((cell) => cell.code)
                          .where((code) => code != '?')
                          .toSet())
                    ActionChip(
                      label: Text(
                        '$code · ${timeText(mapping[code])}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      onPressed: busy
                          ? null
                          : () async {
                              final chosen = await editType(mapping[code]);
                              if (chosen != null && mounted) {
                                setState(() => mapping[code] = chosen);
                              }
                            },
                    ),
                ],
              ),
              const SizedBox(height: 14),
              GridView.count(
                crossAxisCount: 7,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                childAspectRatio: 0.42,
                mainAxisSpacing: 6,
                crossAxisSpacing: 6,
                children: [
                  for (final cell in parsed)
                    InkWell(
                      key: ValueKey('roster-day-${cell.day}'),
                      borderRadius: BorderRadius.circular(12),
                      onTap: busy
                          ? null
                          : () async {
                              final chosen = await editType(resolve(cell));
                              if (chosen != null && mounted) {
                                setState(() => overrides[cell.day] = chosen);
                              }
                            },
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: resolve(cell) == null
                              ? const Color(0xFFFFEFE5)
                              : AppColors.fill,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '${cell.day}',
                              style: const TextStyle(fontSize: 12),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              cell.code,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              resolve(cell)?.name ?? '제외',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 10),
                            ),
                            if (resolve(cell) != null)
                              InkWell(
                                onTap: busy
                                    ? null
                                    : () => setState(
                                        () => overrides[cell.day] = null,
                                      ),
                                child: Padding(
                                  padding: EdgeInsets.only(top: 3),
                                  child: Text(
                                    '빼기',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: AppColors.secondaryLabel,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                '${parsed.length - unresolved}개 저장 가능 · $unresolved개 제외',
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 14),
              FilledButton(
                key: const ValueKey('roster-save'),
                onPressed: busy || unresolved == parsed.length ? null : save,
                child: Text(
                  saving ? '저장 중…' : '확인한 근무 ${parsed.length - unresolved}개 저장',
                ),
              ),
            ],
          ],
          if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS)
            const Padding(
              padding: EdgeInsets.only(top: 16),
              child: Text(
                '사진 인식은 현재 iPhone에서 지원해요. 다른 기기에서는 근무표의 직접 입력을 이용해 주세요.',
              ),
            ),
        ],
      ),
    );
  }
}

class _CodeEditor extends StatefulWidget {
  const _CodeEditor({required this.types, this.initial});
  final List<ShiftType> types;
  final ShiftType? initial;
  @override
  State<_CodeEditor> createState() => _CodeEditorState();
}

class _CodeEditorState extends State<_CodeEditor> {
  bool startValid = true, endValid = true;
  late ShiftType type = widget.initial ?? widget.types.first;
  late TimeOfDay start = type.startTime ?? const TimeOfDay(hour: 9, minute: 0),
      end = type.endTime ?? const TimeOfDay(hour: 18, minute: 0);
  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        8,
        24,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            '근무 종류와 시간',
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: type.id,
            isExpanded: true,
            items: widget.types
                .map((t) => DropdownMenuItem(value: t.id, child: Text(t.name)))
                .toList(),
            onChanged: (id) {
              if (id != null) {
                setState(() {
                  type = widget.types.firstWhere((t) => t.id == id);
                  start = type.startTime ?? start;
                  end = type.endTime ?? end;
                  startValid = true;
                  endValid = true;
                });
              }
            },
          ),
          if (!type.isOff) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TimeInput(
                    fieldWidth: ((MediaQuery.sizeOf(context).width - 112) / 4)
                        .clamp(28.0, 58.0),
                    key: ValueKey('start-${type.id}'),
                    initialTime: start,
                    onChanged: (v) {
                      if (v != null) setState(() => start = v);
                      setState(() => startValid = v != null);
                    },
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10),
                  child: Text('–'),
                ),
                Expanded(
                  child: TimeInput(
                    fieldWidth: ((MediaQuery.sizeOf(context).width - 112) / 4)
                        .clamp(28.0, 58.0),
                    key: ValueKey('end-${type.id}'),
                    initialTime: end,
                    onChanged: (v) {
                      if (v != null) setState(() => end = v);
                      setState(() => endValid = v != null);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (end.hour * 60 + end.minute <= start.hour * 60 + start.minute)
              Text(
                '종료 시간은 다음 날짜로 저장돼요.',
                style: TextStyle(fontSize: 12, color: AppColors.secondaryLabel),
              ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: !type.isOff && (!startValid || !endValid)
                ? null
                : () => Navigator.pop(
                    context,
                    ShiftType(
                      id: type.id,
                      name: type.name,
                      startTime: type.isOff ? null : start,
                      endTime: type.isOff ? null : end,
                      colorIndex: type.colorIndex,
                      customColorValue: type.customColorValue,
                      displayText: type.displayText,
                      isOff: type.isOff,
                      leaveDays: type.leaveDays,
                    ),
                  ),
            child: const Text('이 근무로 적용'),
          ),
        ],
      ),
    ),
  );
}
