import 'package:flutter/material.dart';
import '../theme.dart';
import '../widgets/primitives.dart';
import '../services/firebase_service.dart';

// ─── SHARED SHEET SCAFFOLD ───────────────────────────────────
class _Sheet extends StatelessWidget {
  final Widget child;
  const _Sheet({required this.child});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
        decoration: const BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(child: Container(
              width: 36, height: 3,
              decoration: BoxDecoration(color: C.dim, borderRadius: BorderRadius.circular(2)),
            )),
            const SizedBox(height: 18),
            Flexible(child: child),
          ],
        ),
      ),
    );
  }
}

// ─── LOG FUEL SHEET ──────────────────────────────────────────
class LogFuelSheet extends StatefulWidget {
  const LogFuelSheet({super.key});

  static void show(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const LogFuelSheet(),
    );
  }

  @override
  State<LogFuelSheet> createState() => _LogFuelSheetState();
}

class _LogFuelSheetState extends State<LogFuelSheet> {
  final _nameCtrl  = TextEditingController();
  final _kcalCtrl  = TextEditingController();
  final _protCtrl  = TextEditingController();
  final _carbCtrl  = TextEditingController();
  final _fatCtrl   = TextEditingController();
  bool _saving = false;

  // Emoji picker selection
  String _emoji = '🍽';
  final _emojis = ['🍽', '🥣', '🥤', '🥦', '🍝', '🍛', '🫕', '🍱', '🥗', '🍜'];

  @override
  void dispose() {
    _nameCtrl.dispose(); _kcalCtrl.dispose(); _protCtrl.dispose();
    _carbCtrl.dispose(); _fatCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    final kcal = int.tryParse(_kcalCtrl.text) ?? 0;
    if (name.isEmpty || kcal == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter meal name and calories'), backgroundColor: C.red),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final now = DateTime.now();
      await FirebaseService.logMeal({
        'name': name,
        'emoji': _emoji,
        'kcal': kcal,
        'protein': double.tryParse(_protCtrl.text) ?? 0,
        'carbs': double.tryParse(_carbCtrl.text) ?? 0,
        'fat': double.tryParse(_fatCtrl.text) ?? 0,
        'time': '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
      });
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed: $e'), backgroundColor: C.red),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _Sheet(child: SingleChildScrollView(child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('LOG FUEL', style: F.orb(size: 16, color: C.orange)),
        const SizedBox(height: 14),

        // Emoji picker
        Text('ICON', style: F.raj(size: 9, weight: FontWeight.w700, color: C.muted)),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: _emojis.map((e) => GestureDetector(
            onTap: () => setState(() => _emoji = e),
            child: Container(
              margin: const EdgeInsets.only(right: 8),
              width: 40, height: 40,
              decoration: BoxDecoration(
                color: _emoji == e ? C.orange : C.raised,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _emoji == e ? C.orange : C.border),
              ),
              alignment: Alignment.center,
              child: Text(e, style: const TextStyle(fontSize: 20)),
            ),
          )).toList()),
        ),
        const SizedBox(height: 14),

        _SheetField(label: 'MEAL NAME', ctrl: _nameCtrl, hint: 'e.g. Paneer Rice Stir-fry'),
        const SizedBox(height: 12),
        _SheetField(label: 'CALORIES (KCAL)', ctrl: _kcalCtrl, hint: '0', numeric: true),
        const SizedBox(height: 12),

        // Macros in a row
        Row(children: [
          Expanded(child: _SheetField(label: 'PROTEIN (G)', ctrl: _protCtrl, hint: '0', numeric: true)),
          const SizedBox(width: 8),
          Expanded(child: _SheetField(label: 'CARBS (G)', ctrl: _carbCtrl, hint: '0', numeric: true)),
          const SizedBox(width: 8),
          Expanded(child: _SheetField(label: 'FAT (G)', ctrl: _fatCtrl, hint: '0', numeric: true)),
        ]),
        const SizedBox(height: 20),

        GestureDetector(
          onTap: _saving ? null : _save,
          child: Container(
            width: double.infinity, padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: C.orange, borderRadius: BorderRadius.circular(8)),
            alignment: Alignment.center,
            child: _saving
                ? const SizedBox(width: 18, height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : Text('RECORD FUEL',
                    style: F.raj(size: 13, weight: FontWeight.w700, color: Colors.white)),
          ),
        ),
      ],
    )));
  }
}

// ─── LOG SPEND SHEET ─────────────────────────────────────────
class LogSpendSheet extends StatefulWidget {
  const LogSpendSheet({super.key});

  static void show(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const LogSpendSheet(),
    );
  }

  @override
  State<LogSpendSheet> createState() => _LogSpendSheetState();
}

class _LogSpendSheetState extends State<LogSpendSheet> {
  int _selCat = 0;
  bool _saving = false;
  final _amtCtrl  = TextEditingController();
  final _descCtrl = TextEditingController();

  final _cats = [
    {'emoji': '🍽', 'label': 'Meals'},
    {'emoji': '🛒', 'label': 'Pantry'},
    {'emoji': '🥦', 'label': 'Produce'},
    {'emoji': '🚌', 'label': 'Transport'},
    {'emoji': '💊', 'label': 'Health'},
    {'emoji': '🎭', 'label': 'Entertain'},
    {'emoji': '⚙️', 'label': 'Other'},
  ];

  @override
  void dispose() {
    _amtCtrl.dispose(); _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amt = double.tryParse(_amtCtrl.text);
    if (amt == null || amt <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid amount'), backgroundColor: C.red),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final cat = _cats[_selCat];
      await FirebaseService.logTransaction({
        'amount': amt,
        'description': _descCtrl.text.trim().isEmpty ? cat['label'] : _descCtrl.text.trim(),
        'category': cat['label'],
        'emoji': cat['emoji'],
        'date': FirebaseService.todayKey,
      });
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed: $e'), backgroundColor: C.red),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _Sheet(child: SingleChildScrollView(child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('LOG SPEND', style: F.orb(size: 16, color: C.orange)),
        const SizedBox(height: 16),

        Text('AMOUNT (₹)', style: F.raj(size: 9, weight: FontWeight.w700, color: C.muted)),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          decoration: BoxDecoration(
            color: C.raised, border: Border.all(color: C.orange),
            borderRadius: BorderRadius.circular(7),
          ),
          child: TextField(
            controller: _amtCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            autofocus: true,
            style: F.mono(size: 22, color: C.text),
            decoration: InputDecoration(
              border: InputBorder.none,
              prefixText: '₹ ',
              prefixStyle: F.mono(size: 22, color: C.muted),
              hintText: '0',
              hintStyle: F.mono(size: 22, color: C.dim),
            ),
          ),
        ),
        const SizedBox(height: 14),

        Text('CATEGORY', style: F.raj(size: 9, weight: FontWeight.w700, color: C.muted)),
        const SizedBox(height: 8),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8, crossAxisSpacing: 8,
          childAspectRatio: 1,
          children: _cats.asMap().entries.map((e) => GestureDetector(
            onTap: () => setState(() => _selCat = e.key),
            child: Container(
              decoration: BoxDecoration(
                color: _selCat == e.key ? C.orange : C.raised,
                border: Border.all(color: _selCat == e.key ? C.orange : C.border),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(e.value['emoji']!, style: const TextStyle(fontSize: 18)),
                const SizedBox(height: 3),
                Text(e.value['label']!, style: F.raj(size: 8, weight: FontWeight.w700,
                    color: _selCat == e.key ? Colors.white : C.muted)),
              ]),
            ),
          )).toList(),
        ),
        const SizedBox(height: 14),

        _SheetField(label: 'DESCRIPTION (optional)', ctrl: _descCtrl, hint: 'e.g. Zepto: Milk Pack'),
        const SizedBox(height: 16),

        GestureDetector(
          onTap: _saving ? null : _save,
          child: Container(
            width: double.infinity, padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: C.orange, borderRadius: BorderRadius.circular(8)),
            alignment: Alignment.center,
            child: _saving
                ? const SizedBox(width: 18, height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : Text('RECORD SPEND',
                    style: F.raj(size: 13, weight: FontWeight.w700, color: Colors.white)),
          ),
        ),
      ],
    )));
  }
}

// ─── FILE EVENT SHEET ────────────────────────────────────────
class FileEventSheet extends StatefulWidget {
  const FileEventSheet({super.key});

  static void show(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const FileEventSheet(),
    );
  }

  @override
  State<FileEventSheet> createState() => _FileEventSheetState();
}

class _FileEventSheetState extends State<FileEventSheet> {
  String _type = 'TASK';
  bool _saving = false;
  final _titleCtrl  = TextEditingController();
  final _dateCtrl   = TextEditingController();
  final _timeCtrl   = TextEditingController();
  final _notesCtrl  = TextEditingController();
  final _amountCtrl = TextEditingController();
  int _selExpCat = 0;

  final _types = [
    {'t': 'MEETING',  'emoji': '🤝', 'color': C.protBlue},
    {'t': 'TASK',     'emoji': '📋', 'color': C.orange},
    {'t': 'STUDY',    'emoji': '📡', 'color': C.carbGreen},
    {'t': 'EXAM',     'emoji': '🚨', 'color': C.red},
    {'t': 'REMINDER', 'emoji': '🔔', 'color': C.cyan},
    {'t': 'HABIT',    'emoji': '🔁', 'color': C.purple},
    {'t': 'EXPENSE',  'emoji': '💸', 'color': C.amber},
  ];

  final _expCats = [
    {'emoji': '🍽', 'label': 'Meals'},
    {'emoji': '🛒', 'label': 'Pantry'},
    {'emoji': '🚌', 'label': 'Transport'},
    {'emoji': '💊', 'label': 'Health'},
    {'emoji': '🎭', 'label': 'Entertain'},
    {'emoji': '⚙️', 'label': 'Other'},
  ];

  @override
  void dispose() {
    _titleCtrl.dispose(); _dateCtrl.dispose();
    _timeCtrl.dispose(); _notesCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_titleCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter event title'), backgroundColor: C.red),
      );
      return;
    }
    if (_type == 'EXPENSE' && double.tryParse(_amountCtrl.text) == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid amount for expense'), backgroundColor: C.red),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final activeType = _types.firstWhere((t) => t['t'] == _type);
      final cat = _expCats[_selExpCat];
      await FirebaseService.addEvent({
        'type'    : _type,
        'emoji'   : _type == 'EXPENSE' ? cat['emoji'] : activeType['emoji'],
        'title'   : _titleCtrl.text.trim(),
        'date'    : _dateCtrl.text.trim().isEmpty ? FirebaseService.todayKey : _dateCtrl.text.trim(),
        'time'    : _timeCtrl.text.trim().isEmpty ? '--:--' : _timeCtrl.text.trim(),
        'notes'   : _notesCtrl.text.trim(),
        'priority': _type == 'EXAM' ? 'CRITICAL' : _type == 'TASK' ? 'HIGH' : 'MED',
        'color'   : (activeType['color'] as Color).value,
        'done'    : false,
        if (_type == 'EXPENSE') 'amount'  : double.tryParse(_amountCtrl.text) ?? 0,
        if (_type == 'EXPENSE') 'category': cat['label'],
      });
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed: $e'), backgroundColor: C.red),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeType = _types.firstWhere((t) => t['t'] == _type);
    final activeColor = activeType['color'] as Color;

    return _Sheet(child: SingleChildScrollView(child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('FILE EVENT', style: F.orb(size: 16, color: C.orange)),
        const SizedBox(height: 14),
        Text('EVENT TYPE', style: F.raj(size: 9, weight: FontWeight.w700, color: C.muted)),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: _types.map((t) {
          final isActive = _type == t['t'];
          final c = t['color'] as Color;
          return GestureDetector(
            onTap: () => setState(() => _type = t['t'] as String),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: isActive ? c : C.raised,
                border: Border.all(color: isActive ? c : C.border),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text('${t['emoji']} ${t['t']}',
                  style: F.raj(size: 9, weight: FontWeight.w700,
                      color: isActive ? Colors.white : C.muted)),
            ),
          );
        }).toList()),
        const SizedBox(height: 14),

        _SheetField(label: 'TITLE', ctrl: _titleCtrl, hint: _type == 'EXPENSE' ? 'e.g. Zepto grocery run' : 'Event name'),
        const SizedBox(height: 12),

        // ── EXPENSE-specific fields ──────────────────────
        if (_type == 'EXPENSE') ...[
          Text('AMOUNT (₹)', style: F.raj(size: 9, weight: FontWeight.w700, color: C.muted)),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: C.raised,
              border: Border.all(color: C.amber),
              borderRadius: BorderRadius.circular(7),
            ),
            child: TextField(
              controller: _amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: F.mono(size: 18, weight: FontWeight.w700, color: C.text),
              decoration: InputDecoration(
                border: InputBorder.none,
                prefixText: '₹ ',
                prefixStyle: F.mono(size: 18, color: C.muted),
                hintText: '0',
                hintStyle: F.mono(size: 18, color: C.dim),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text('CATEGORY', style: F.raj(size: 9, weight: FontWeight.w700, color: C.muted)),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _expCats.asMap().entries.map((entry) {
                final isActive = _selExpCat == entry.key;
                return GestureDetector(
                  onTap: () => setState(() => _selExpCat = entry.key),
                  child: Container(
                    margin: const EdgeInsets.only(right: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: isActive ? C.amber : C.raised,
                      border: Border.all(color: isActive ? C.amber : C.border),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${entry.value['emoji']} ${entry.value['label']}',
                      style: F.raj(size: 9, weight: FontWeight.w700,
                          color: isActive ? Colors.white : C.muted),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Tap the event in Flight Plan and tap again to mark it 🏁 LOGGED.',
            style: F.raj(size: 9, color: C.dim),
          ),
          const SizedBox(height: 12),
        ],

        Row(children: [
          Expanded(child: _SheetField(
            label: 'DATE (YYYY-MM-DD)', ctrl: _dateCtrl, hint: FirebaseService.todayKey,
            readOnly: true,
            onTap: () async {
              final date = await showDatePicker(
                context: context,
                initialDate: DateTime.now(),
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
              );
              if (date != null) {
                setState(() => _dateCtrl.text = FirebaseService.dateKey(date));
              }
            },
          )),
          const SizedBox(width: 8),
          Expanded(child: _SheetField(
            label: 'TIME (HH:MM)', ctrl: _timeCtrl, hint: '10:00',
            readOnly: true,
            onTap: () async {
              final time = await showTimePicker(
                context: context,
                initialTime: TimeOfDay.now(),
              );
              if (time != null) {
                final h = time.hour.toString().padLeft(2, '0');
                final m = time.minute.toString().padLeft(2, '0');
                setState(() => _timeCtrl.text = '$h:$m');
              }
            },
          )),
        ]),
        const SizedBox(height: 12),
        _SheetField(label: 'NOTES (optional)', ctrl: _notesCtrl, hint: 'Any details...'),
        const SizedBox(height: 16),

        GestureDetector(
          onTap: _saving ? null : _save,
          child: Container(
            width: double.infinity, padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: activeColor, borderRadius: BorderRadius.circular(8)),
            alignment: Alignment.center,
            child: _saving
                ? const SizedBox(width: 18, height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : Text('FILE EVENT',
                    style: F.raj(size: 13, weight: FontWeight.w700, color: Colors.white)),
          ),
        ),
      ],
    )));
  }
}

// ─── REUSABLE SHEET FIELD ────────────────────────────────────
class _SheetField extends StatelessWidget {
  final String label, hint;
  final TextEditingController ctrl;
  final bool numeric;
  final VoidCallback? onTap;
  final bool readOnly;
  const _SheetField({
    required this.label,
    required this.ctrl,
    required this.hint,
    this.numeric = false,
    this.onTap,
    this.readOnly = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: F.raj(size: 9, weight: FontWeight.w700, color: C.muted)),
      const SizedBox(height: 6),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: C.raised, border: Border.all(color: C.border),
          borderRadius: BorderRadius.circular(7),
        ),
        child: TextField(
          controller: ctrl,
          keyboardType: numeric ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
          onTap: onTap,
          readOnly: readOnly,
          style: F.mono(size: 13, color: C.text),
          decoration: InputDecoration(
            border: InputBorder.none,
            hintText: hint,
            hintStyle: F.mono(size: 13, color: C.dim),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 8),
          ),
        ),
      ),
    ]);
  }
}
