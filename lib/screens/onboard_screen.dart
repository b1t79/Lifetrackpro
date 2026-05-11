import 'package:flutter/material.dart';
import '../theme.dart';
import '../widgets/primitives.dart';
import '../services/firebase_service.dart';

class OnboardScreen extends StatefulWidget {
  final VoidCallback onComplete;
  const OnboardScreen({super.key, required this.onComplete});
  @override
  State<OnboardScreen> createState() => _OnboardScreenState();
}

class _OnboardScreenState extends State<OnboardScreen> {
  int _step = 0;
  bool _saving = false;

  // ── User inputs ──────────────────────────────────────────
  String _gender   = 'MALE';
  int    _activity = 1;   // 0=sedentary 1=light 2=moderate 3=active
  int    _pace     = 1;   // 0=maintain 1=slow 2=steady 3=aggressive
  // Custom step goal — null means use activity-derived default
  int?   _customSteps;

  final _nameCtrl   = TextEditingController();
  final _ageCtrl    = TextEditingController();
  final _weightCtrl = TextEditingController();
  final _heightCtrl = TextEditingController();
  final _targetCtrl = TextEditingController();
  final _budgetCtrl = TextEditingController(text: '3000');
  final _stepsCtrl  = TextEditingController();
  String _budgetPreset = '₹3K';

  @override
  void initState() {
    super.initState();
    // Every keystroke triggers setState → _canProceed() and all targets recompute
    for (final c in [_nameCtrl, _ageCtrl, _weightCtrl, _heightCtrl,
                     _targetCtrl, _budgetCtrl, _stepsCtrl]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in [_nameCtrl, _ageCtrl, _weightCtrl, _heightCtrl,
                     _targetCtrl, _budgetCtrl, _stepsCtrl]) {
      c.dispose();
    }
    super.dispose();
  }

  // ════════════════════════════════════════════════════════
  //  CALCULATION ENGINE
  // ════════════════════════════════════════════════════════

  double get _w => double.tryParse(_weightCtrl.text) ?? 0;
  double get _h => double.tryParse(_heightCtrl.text) ?? 0;
  int    get _a => int.tryParse(_ageCtrl.text) ?? 0;
  double get _tw => double.tryParse(_targetCtrl.text) ?? _w;
  bool   get _hasBasics => _w > 0 && _h > 0 && _a > 0;

  /// Mifflin-St Jeor BMR (kcal/day)
  double get _bmr {
    if (!_hasBasics) return 0;
    return _gender == 'MALE'
        ? (10 * _w) + (6.25 * _h) - (5 * _a) + 5
        : (10 * _w) + (6.25 * _h) - (5 * _a) - 161;
  }

  /// TDEE = BMR × activity multiplier
  double get _tdee {
    const multipliers = [1.2, 1.375, 1.55, 1.725];
    return _bmr * multipliers[_activity];
  }

  /// Caloric deficit/surplus based on PACE selection
  /// Pace is only meaningful when target ≠ current weight.
  /// 0.5kg fat ≈ 3850 kcal, so per-week deficits:
  ///   slow       = −0.25 kg/wk = −275 kcal/day
  ///   steady     = −0.5  kg/wk = −550 kcal/day
  ///   aggressive = −1.0  kg/wk = −1100 kcal/day
  double get _adjustment {
    final losing  = _tw < _w - 0.5;
    final gaining = _tw > _w + 0.5;
    if (!losing && !gaining) return 0; // maintain
    if (gaining) return 300; // lean bulk surplus
    // losing
    return switch (_pace) {
      0 => 0,
      1 => -275,
      2 => -550,
      _ => -1100,
    };
  }

  /// Final calorie target — clamped to safe range
  int get _calorieTarget {
    if (!_hasBasics) return 0;
    return (_tdee + _adjustment).round().clamp(1200, 5000);
  }

  /// Protein: scales with activity level and body weight
  /// Sedentary: 1.2 g/kg | Light: 1.6 g/kg | Moderate: 2.0 g/kg | Active: 2.2 g/kg
  int get _proteinG {
    if (_w == 0) return 0;
    const factors = [1.2, 1.6, 2.0, 2.2];
    return (factors[_activity] * _w).round();
  }

  /// Fat: MAX of (0.8 g/kg minimum for hormonal health) and (25% of calories)
  /// Using 30% of calories as the target, floored by the body-weight minimum.
  int get _fatG {
    if (_w == 0 || _calorieTarget == 0) return 0;
    final fromCalories = ((_calorieTarget * 0.30) / 9).round();
    final minimum      = (0.8 * _w).round(); // never go below 0.8g/kg
    return fromCalories.clamp(minimum, 999);
  }

  /// Carbs: whatever calories remain after protein and fat are allocated
  int get _carbG {
    if (_calorieTarget == 0) return 0;
    final proteinCal = _proteinG * 4;
    final fatCal     = _fatG * 9;
    final remaining  = _calorieTarget - proteinCal - fatCal;
    return ((remaining / 4).round()).clamp(50, 800);
  }

  /// Water: 35 ml/kg — standard sports-science recommendation
  int get _waterMl {
    if (_w == 0) return 0;
    return (_w * 35).round();
  }

  /// Step goal: activity-derived default, overridden by custom input
  int get _stepGoal {
    // Custom input takes priority
    final custom = int.tryParse(_stepsCtrl.text);
    if (custom != null && custom > 0) return custom;
    // Activity-derived defaults
    const defaults = [6000, 8000, 10000, 12000];
    return defaults[_activity];
  }

  /// BMI for display
  double get _bmi {
    if (_w == 0 || _h == 0) return 0;
    final hM = _h / 100;
    return _w / (hM * hM);
  }

  String get _bmiLabel {
    final b = _bmi;
    if (b == 0) return '';
    if (b < 18.5) return 'UNDERWEIGHT';
    if (b < 25)   return 'NORMAL';
    if (b < 30)   return 'OVERWEIGHT';
    return 'OBESE';
  }

  // ════════════════════════════════════════════════════════
  //  VALIDATION
  // ════════════════════════════════════════════════════════

  bool _canProceed() => switch (_step) {
    0 => _nameCtrl.text.trim().isNotEmpty && _ageCtrl.text.trim().isNotEmpty,
    1 => _weightCtrl.text.trim().isNotEmpty && _heightCtrl.text.trim().isNotEmpty,
    _ => _budgetCtrl.text.trim().isNotEmpty,
  };

  // ════════════════════════════════════════════════════════
  //  SAVE
  // ════════════════════════════════════════════════════════

  Future<void> _saveAndLaunch() async {
    setState(() => _saving = true);
    try {
      await FirebaseService.saveProfile({
        'name'          : _nameCtrl.text.trim(),
        'age'           : _a,
        'gender'        : _gender,
        'weightKg'      : _w,
        'heightCm'      : _h,
        'targetWeightKg': _tw,
        'activityLevel' : _activity,
        'pace'          : _pace,
        'bmi'           : double.parse(_bmi.toStringAsFixed(1)),
        // Calculated targets — all from real inputs
        'calorieTarget' : _calorieTarget,
        'proteinTargetG': _proteinG,
        'carbTargetG'   : _carbG,
        'fatTargetG'    : _fatG,
        'waterTargetMl' : _waterMl,
        'stepTarget'    : _stepGoal,
        'monthlyBudget' : double.tryParse(_budgetCtrl.text) ?? 3000,
        'onboardedAt'   : DateTime.now().toIso8601String(),
      });
      widget.onComplete();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Save failed: $e'), backgroundColor: C.red),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ════════════════════════════════════════════════════════
  //  BUILD
  // ════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    const meta = [
      {'title': 'INITIALISING\nCREW PROFILE',
       'sub'  : 'Your targets are calculated live from your actual biometrics.'},
      {'title': 'LOAD\nBIOMETRICS',
       'sub'  : 'Enter your stats. All targets update instantly as you type.'},
      {'title': 'SET MONTHLY\nRUNWAY',
       'sub'  : 'Budget pacing and runway are calculated from this amount.'},
    ];

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Progress bar
        ClipRRect(
          borderRadius: BorderRadius.circular(1),
          child: LinearProgressIndicator(
            value: (_step + 1) / 3, minHeight: 2,
            backgroundColor: C.raised,
            valueColor: const AlwaysStoppedAnimation<Color>(C.orange),
          ),
        ),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerRight,
          child: Text('SECTOR ${_step + 1} OF 3',
              style: F.mono(size: 9, color: C.muted)),
        ),
        const SizedBox(height: 24),

        Expanded(child: SingleChildScrollView(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(meta[_step]['title']!, style: F.orb(size: 26, color: C.text)),
            const SizedBox(height: 8),
            Text(meta[_step]['sub']!, style: F.raj(size: 13, color: C.muted)),
            const SizedBox(height: 30),
            if (_step == 0) _step0(),
            if (_step == 1) _step1(),
            if (_step == 2) _step2(),
          ],
        ))),
        const SizedBox(height: 16),

        // Next / Launch button
        GestureDetector(
          onTap: (!_canProceed() || _saving) ? null : () {
            if (_step < 2) setState(() => _step++);
            else _saveAndLaunch();
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: double.infinity, padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _canProceed() ? C.orange : C.raised,
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: _saving
                ? const SizedBox(width: 20, height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : Text(
                    _step < 2 ? 'NEXT SECTOR →' : 'LAUNCH PITWALL →',
                    style: F.raj(size: 14, weight: FontWeight.w700,
                        color: _canProceed() ? Colors.white : C.dim),
                  ),
          ),
        ),
      ]),
    );
  }

  // ════════════════════════════════════════════════════════
  //  STEP 0 — Name · Age · Gender
  // ════════════════════════════════════════════════════════
  Widget _step0() => Column(children: [
    _Field(label: 'CALL SIGN (NAME)', ctrl: _nameCtrl, hint: 'Your name'),
    const SizedBox(height: 14),
    _Field(label: 'AGE (YEARS)', ctrl: _ageCtrl, hint: '22', numeric: true),
    const SizedBox(height: 14),
    _Label('CREW TYPE'),
    const SizedBox(height: 7),
    Row(children: ['MALE', 'FEMALE'].map((g) {
      final isMale = g == 'MALE';
      final active = _gender == g;
      return Expanded(child: GestureDetector(
        onTap: () => setState(() => _gender = g),
        child: Container(
          margin: EdgeInsets.only(right: isMale ? 8 : 0),
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: active ? C.orange : C.raised,
            border: Border.all(color: active ? C.orange : C.border),
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: Text(g, style: F.raj(size: 13, weight: FontWeight.w700,
              color: active ? Colors.white : C.muted)),
        ),
      ));
    }).toList()),
  ]);

  // ════════════════════════════════════════════════════════
  //  STEP 1 — Weight · Height · Target · Activity · Pace · Steps
  // ════════════════════════════════════════════════════════
  Widget _step1() {
    final actLabels = ['SEDENTARY', 'LIGHT', 'MODERATE', 'ACTIVE'];
    final paceLabels = ['MAINTAIN', 'SLOW\n−0.25kg/wk', 'STEADY\n−0.5kg/wk', 'FAST\n−1kg/wk'];
    final paceColors = [C.green, C.cyan, C.orange, C.red];

    // Pace section is only relevant when target weight differs from current
    final showPace = _w > 0 && (_tw - _w).abs() > 0.5;
    final losing   = _tw < _w - 0.5;
    final gaining  = _tw > _w + 0.5;

    return Column(children: [
      // Weight & Height side by side
      Row(children: [
        Expanded(child: _Field(label: 'WEIGHT (KG)', ctrl: _weightCtrl, hint: '70.0', numeric: true)),
        const SizedBox(width: 10),
        Expanded(child: _Field(label: 'HEIGHT (CM)', ctrl: _heightCtrl, hint: '170', numeric: true)),
      ]),
      const SizedBox(height: 13),
      _Field(label: 'TARGET WEIGHT (KG)', ctrl: _targetCtrl, hint: 'Leave blank to maintain'),
      const SizedBox(height: 13),

      // Activity level
      _Label('ACTIVITY LEVEL'),
      const SizedBox(height: 7),
      Row(children: actLabels.asMap().entries.map((e) => Expanded(child: GestureDetector(
        onTap: () => setState(() => _activity = e.key),
        child: Container(
          margin: EdgeInsets.only(right: e.key < 3 ? 5 : 0),
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: _activity == e.key ? C.orange : C.raised,
            border: Border.all(color: _activity == e.key ? C.orange : C.border),
            borderRadius: BorderRadius.circular(6),
          ),
          alignment: Alignment.center,
          child: Text(e.value,
              style: F.raj(size: 8, weight: FontWeight.w700,
                  color: _activity == e.key ? Colors.white : C.muted),
              textAlign: TextAlign.center),
        ),
      ))).toList()),
      const SizedBox(height: 13),

      // Pace selector — only appears after target weight entered
      if (showPace) ...[
        _Label(losing ? 'WEIGHT LOSS PACE' : 'WEIGHT GAIN PACE'),
        const SizedBox(height: 4),
        Text(
          losing
              ? 'Deficit calculated from your pace, not a fixed number.'
              : 'Surplus of +300 kcal/day for lean muscle gain.',
          style: F.raj(size: 10, color: C.muted),
        ),
        const SizedBox(height: 8),
        if (losing)
          Row(children: List.generate(4, (i) => Expanded(child: GestureDetector(
            onTap: () => setState(() => _pace = i),
            child: Container(
              margin: EdgeInsets.only(right: i < 3 ? 6 : 0),
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: BoxDecoration(
                color: _pace == i ? paceColors[i] : C.raised,
                border: Border.all(color: _pace == i ? paceColors[i] : C.border),
                borderRadius: BorderRadius.circular(6),
              ),
              alignment: Alignment.center,
              child: Text(paceLabels[i],
                  style: F.raj(size: 8, weight: FontWeight.w700,
                      color: _pace == i ? Colors.white : C.muted),
                  textAlign: TextAlign.center),
            ),
          )))),
        const SizedBox(height: 13),
      ],

      // Custom step goal
      _Label('DAILY STEP GOAL'),
      const SizedBox(height: 4),
      Text('Activity-derived default: $_stepGoal steps. Override below if needed.',
          style: F.raj(size: 10, color: C.muted)),
      const SizedBox(height: 7),
      _Field(label: '', ctrl: _stepsCtrl, hint: '$_stepGoal steps (optional)', numeric: true),
      const SizedBox(height: 13),

      // Live calculated targets preview — only when data is entered
      if (_hasBasics) _TargetPreview(
        calorieTarget : _calorieTarget,
        proteinG      : _proteinG,
        carbG         : _carbG,
        fatG          : _fatG,
        waterMl       : _waterMl,
        stepGoal      : _stepGoal,
        bmi           : _bmi,
        bmiLabel      : _bmiLabel,
        tdee          : _tdee.round(),
        adjustment    : _adjustment.round(),
        losing        : losing,
        gaining       : gaining,
      ),
    ]);
  }

  // ════════════════════════════════════════════════════════
  //  STEP 2 — Budget
  // ════════════════════════════════════════════════════════
  Widget _step2() {
    final presets = ['₹2K', '₹3K', '₹5K', '₹8K'];
    final values  = {'₹2K': '2000', '₹3K': '3000', '₹5K': '5000', '₹8K': '8000'};
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _Label('MONTHLY BUDGET (₹)'),
      const SizedBox(height: 7),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        decoration: BoxDecoration(
          color: C.raised, border: Border.all(color: C.orange),
          borderRadius: BorderRadius.circular(8),
        ),
        child: TextField(
          controller: _budgetCtrl,
          keyboardType: TextInputType.number,
          style: F.mono(size: 26, weight: FontWeight.w700, color: C.text),
          decoration: InputDecoration(
            border: InputBorder.none,
            prefixText: '₹',
            prefixStyle: F.mono(size: 26, weight: FontWeight.w700, color: C.text),
          ),
        ),
      ),
      const SizedBox(height: 12),
      Row(children: presets.asMap().entries.map((e) => Expanded(child: GestureDetector(
        onTap: () => setState(() {
          _budgetPreset = e.value;
          _budgetCtrl.text = values[e.value]!;
        }),
        child: Container(
          margin: EdgeInsets.only(right: e.key < 3 ? 8 : 0),
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: _budgetPreset == e.value ? C.orange : C.raised,
            border: Border.all(color: _budgetPreset == e.value ? C.orange : C.border),
            borderRadius: BorderRadius.circular(7),
          ),
          alignment: Alignment.center,
          child: Text(e.value,
              style: F.mono(size: 12, weight: FontWeight.w700,
                  color: _budgetPreset == e.value ? Colors.white : C.muted)),
        ),
      ))).toList()),
    ]);
  }
}

// ════════════════════════════════════════════════════════
//  TARGET PREVIEW CARD
// ════════════════════════════════════════════════════════
class _TargetPreview extends StatelessWidget {
  final int calorieTarget, proteinG, carbG, fatG, waterMl, stepGoal, tdee, adjustment;
  final double bmi;
  final String bmiLabel;
  final bool losing, gaining;

  const _TargetPreview({
    required this.calorieTarget,
    required this.proteinG,
    required this.carbG,
    required this.fatG,
    required this.waterMl,
    required this.stepGoal,
    required this.bmi,
    required this.bmiLabel,
    required this.tdee,
    required this.adjustment,
    required this.losing,
    required this.gaining,
  });

  @override
  Widget build(BuildContext context) {
    final adjText = adjustment == 0
        ? 'MAINTENANCE'
        : adjustment > 0
            ? '+$adjustment kcal SURPLUS'
            : '${adjustment.abs()} kcal DEFICIT';
    final adjColor = adjustment == 0 ? C.green
        : adjustment > 0 ? C.cyan
        : adjustment.abs() > 600 ? C.red : C.amber;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: C.raised, borderRadius: BorderRadius.circular(10),
        border: Border(left: BorderSide(color: C.green, width: 3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('YOUR CALCULATED TARGETS',
              style: F.mono(size: 9, weight: FontWeight.w700, color: C.green)),
          Text('BMI ${bmi.toStringAsFixed(1)} · $bmiLabel',
              style: F.raj(size: 9, color: C.muted)),
        ]),
        const SizedBox(height: 4),
        // Show the math so user understands
        Text('TDEE $tdee kcal  →  $adjText',
            style: F.mono(size: 8, color: adjColor)),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 10),
          child: Divider(color: Color(0xFF252525), height: 1),
        ),
        // Macro targets
        Row(children: [
          _MacroCell('CALORIES', '$calorieTarget', 'kcal', C.orange),
          _MacroCell('PROTEIN',  '$proteinG', 'g', C.protBlue),
          _MacroCell('CARBS',    '$carbG',    'g', C.carbGreen),
          _MacroCell('FAT',      '$fatG',     'g', C.fatAmber),
        ]),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 10),
          child: Divider(color: Color(0xFF252525), height: 1),
        ),
        // Other targets
        Row(children: [
          _MacroCell('WATER',  '${waterMl}', 'ml', C.cyan),
          _MacroCell('STEPS',  '$stepGoal',  '/day', C.text),
        ]),
        const SizedBox(height: 8),
        // Macro split percentages
        Text(
          'Macro split: P ${((proteinG * 4 / calorieTarget) * 100).round()}% · '
          'C ${((carbG * 4 / calorieTarget) * 100).round()}% · '
          'F ${((fatG * 9 / calorieTarget) * 100).round()}%',
          style: F.raj(size: 9, color: C.muted),
        ),
      ]),
    );
  }
}

class _MacroCell extends StatelessWidget {
  final String label, value, unit;
  final Color color;
  const _MacroCell(this.label, this.value, this.unit, this.color);

  @override
  Widget build(BuildContext context) {
    return Expanded(child: Column(children: [
      Text(value,
          style: F.mono(size: 13, weight: FontWeight.w700, color: color)),
      Text(unit, style: F.raj(size: 8, color: C.muted)),
      const SizedBox(height: 2),
      Text(label, style: F.raj(size: 7, weight: FontWeight.w700, color: C.dim),
          textAlign: TextAlign.center),
    ]));
  }
}

// ════════════════════════════════════════════════════════
//  SHARED WIDGETS
// ════════════════════════════════════════════════════════
class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);
  @override
  Widget build(BuildContext context) => Text(text,
      style: F.raj(size: 9, weight: FontWeight.w700, color: C.muted));
}

class _Field extends StatelessWidget {
  final String label, hint;
  final TextEditingController ctrl;
  final bool numeric;
  const _Field({
    required this.label,
    required this.ctrl,
    required this.hint,
    this.numeric = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (label.isNotEmpty) ...[
        Text(label, style: F.raj(size: 9, weight: FontWeight.w700, color: C.muted)),
        const SizedBox(height: 7),
      ],
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        decoration: BoxDecoration(
          color: C.raised,
          border: Border.all(color: C.border),
          borderRadius: BorderRadius.circular(8),
        ),
        child: TextField(
          controller: ctrl,
          keyboardType: numeric
              ? const TextInputType.numberWithOptions(decimal: true)
              : TextInputType.text,
          style: F.mono(size: 15, color: C.text),
          decoration: InputDecoration(
            border: InputBorder.none,
            hintText: hint,
            hintStyle: F.mono(size: 15, color: C.dim),
          ),
        ),
      ),
    ]);
  }
}
