import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:pedometer/pedometer.dart';
import 'package:permission_handler/permission_handler.dart';
import 'theme.dart';
import 'services/firebase_service.dart';
import 'screens/signin_screen.dart';
import 'screens/onboard_screen.dart';
import 'screens/pitwall_screen.dart';
import 'screens/telemetry_screen.dart';
import 'screens/fuel_screen.dart';
import 'screens/flight_screen.dart';
import 'screens/budget_screen.dart';
import 'widgets/sheets.dart';
import 'widgets/primitives.dart';
import 'widgets/nav.dart';

// ─── App-level step notifier ──────────────────────────────────
// Lives at the shell level so ALL screens (pitwall + telemetry)
// always receive live step data regardless of which tab is active.
class StepNotifier extends ChangeNotifier {
  int _steps = 0;
  int get steps => _steps;
  void update(int v) { _steps = v; notifyListeners(); }
}

final stepNotifier = StepNotifier();

class AppShell extends StatefulWidget {
  const AppShell({super.key});
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  String _activeTab = 'pitwall';
  bool? _profileExists;

  // ── Pedometer (app-level, always running) ─────────────────
  StreamSubscription<StepCount>? _stepSub;
  StreamSubscription<PedestrianStatus>? _statusSub;
  int?   _firestoreBaseline;
  int    _rawSteps     = 0;
  String _walkStatus   = 'stopped';
  bool   _permGranted  = false;
  bool   _sensorError  = false;
  Timer? _writeTimer;
  int    _lastWritten  = -1;
  bool   _pedometerStarted = false; // prevent double-start on hot reload

  @override
  void initState() {
    super.initState();
    // Do NOT start pedometer here — uid may be empty if not signed in yet.
    // Pedometer is started in build() once _profileExists == true.
  }

  @override
  void dispose() {
    _stepSub?.cancel();
    _statusSub?.cancel();
    _writeTimer?.cancel();
    super.dispose();
  }

  /// Called once after sign-in is confirmed and uid is valid.
  Future<void> _initPedometer() async {
    if (_pedometerStarted) return; // guard against repeated calls
    _pedometerStarted = true;
    _requestPermissionAndStart();
  }

  Future<void> _requestPermissionAndStart() async {
    final status = await Permission.activityRecognition.request();
    if (!mounted) return;
    setState(() => _permGranted = status.isGranted);
    if (status.isGranted) _startPedometer();
  }

  void _startPedometer() {
    FirebaseService.todayTelemetry.first.then((snap) {
      final data = snap.data() as Map<String, dynamic>? ?? {};
      final saved = (data['stepsBaseline'] as num?)?.toInt();
      if (mounted) setState(() => _firestoreBaseline = saved ?? -1);
      if (_rawSteps > 0) _applyBaseline(_rawSteps);
    });

    _stepSub = Pedometer.stepCountStream.listen((StepCount e) {
      if (!mounted) return;
      _rawSteps = e.steps;
      _applyBaseline(e.steps);
    }, onError: (_) {
      if (mounted) setState(() => _sensorError = true);
    });

    _statusSub = Pedometer.pedestrianStatusStream.listen((PedestrianStatus e) {
      if (mounted) setState(() => _walkStatus = e.status);
    }, onError: (_) {});
  }

  void _applyBaseline(int raw) {
    if (_firestoreBaseline == null) return;
    if (_firestoreBaseline! <= 0) {
      _firestoreBaseline = raw;
      FirebaseService.updateTelemetryField('stepsBaseline', raw);
    }
    final baseline = _firestoreBaseline!;
    final today = raw >= baseline ? (raw - baseline) : raw;
    final todaySteps = today.clamp(0, 999999);
    stepNotifier.update(todaySteps); // notify all listeners

    if (todaySteps != _lastWritten) {
      _writeTimer?.cancel();
      _writeTimer = Timer(const Duration(seconds: 10), () {
        _lastWritten = todaySteps;
        FirebaseService.updateSteps(todaySteps);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseService.authStateChanges,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _loadingScaffold();
        }
        if (!snapshot.hasData) {
          if (_profileExists != null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) setState(() => _profileExists = null);
            });
          }
          return const SignInScreen();
        }
        if (_profileExists == null) {
          _checkProfile();
          return _loadingScaffold();
        }
        if (_profileExists == false) {
          return Scaffold(
            backgroundColor: C.bg,
            body: SafeArea(
              child: OnboardScreen(
                onComplete: () {
                  if (mounted) setState(() => _profileExists = true);
                },
              ),
            ),
          );
        }

        // ── Main app ─────────────────────────────────────
        // Start pedometer here — uid is guaranteed non-empty
        _initPedometer();
        return Scaffold(
          backgroundColor: C.bg,
          body: IndexedStack(
            index: ['pitwall', 'tel', 'fuel', 'flight', 'budget']
                .indexOf(_activeTab),
            children: [
              PitwallScreen(onProfile: _showProfile),
              TelemetryScreen(
                permGranted: _permGranted,
                sensorError: _sensorError,
                walkStatus:  _walkStatus,
              ),
              FuelLoadScreen(onAddMeal: () => LogFuelSheet.show(context)),
              FlightPlanScreen(onAddEvent: () => FileEventSheet.show(context)),
              OpsBudgetScreen(onAddSpend: () => LogSpendSheet.show(context)),
            ],
          ),
          bottomNavigationBar: BottomNav(
            active: _activeTab,
            onTab: (tab) => setState(() => _activeTab = tab),
          ),
        );
      },
    );
  }

  Widget _loadingScaffold() => const Scaffold(
    backgroundColor: C.bg,
    body: Center(child: CircularProgressIndicator(color: C.orange)),
  );

  Future<void> _checkProfile() async {
    try {
      final doc = await FirebaseService.getProfile();
      final data = doc.data() as Map<String, dynamic>?;
      final profileData = data?['profile'] as Map<String, dynamic>?;
      final hasProfile = profileData != null && profileData['onboardedAt'] != null;
      if (mounted) setState(() => _profileExists = hasProfile);
    } catch (_) {
      if (mounted) setState(() => _profileExists = false);
    }
  }

  void _showProfile() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _CrewProfileSheet(),
    );
  }
}

// ─── CREW PROFILE SHEET (editable + macro calculator) ─────────
class _CrewProfileSheet extends StatefulWidget {
  const _CrewProfileSheet();
  @override
  State<_CrewProfileSheet> createState() => _CrewProfileSheetState();
}

class _CrewProfileSheetState extends State<_CrewProfileSheet> {
  final _weightCtrl       = TextEditingController();
  final _targetWeightCtrl = TextEditingController(); // NEW
  final _calCtrl          = TextEditingController();
  final _stepCtrl         = TextEditingController();
  final _waterCtrl        = TextEditingController();
  final _phase1BudgetCtrl = TextEditingController();
  final _phase2BudgetCtrl = TextEditingController();
  final _proteinCtrl      = TextEditingController();
  final _carbCtrl         = TextEditingController();
  final _fatCtrl          = TextEditingController();

  bool _loaded = false;
  bool _saving = false;
  int  _activityIdx = 2; // 0=Sedentary 1=Light 2=Moderate 3=Active 4=Very Active
  double _ratePerWeek = 0.5; // kg to gain or lose per week
  // Result state shown after calculation
  int?    _daysToGoal;
  String? _goalMode;     // 'gain' | 'loss' | 'maintain'
  double? _tdee;
  Map<String, dynamic> _profile = {};

  static const _activityLabels  = ['Sedentary', 'Light', 'Moderate', 'Active', 'Very Active'];
  static const _activityFactors = [1.2, 1.375, 1.55, 1.725, 1.9];
  static const _rateOptions     = [0.25, 0.5, 0.75, 1.0]; // kg/week

  @override
  void initState() {
    super.initState();
    FirebaseService.profileStream.first.then((snap) {
      if (!mounted) return;
      final data = (snap.data() as Map<String, dynamic>?)?['profile']
          as Map<String, dynamic>? ?? {};
      setState(() {
        _profile = data;
        _weightCtrl.text       = '${data['weightKg']        ?? ''}';
        _targetWeightCtrl.text = '${data['targetWeightKg']  ?? ''}';
        _calCtrl.text          = '${data['calorieTarget']    ?? ''}';
        _stepCtrl.text         = '${data['stepTarget']       ?? 10000}';
        _waterCtrl.text        = '${data['waterTargetMl']    ?? ''}';
        _phase1BudgetCtrl.text = '${data['phase1Budget']     ?? 1500}';
        _phase2BudgetCtrl.text = '${data['phase2Budget']     ?? 1500}';
        _proteinCtrl.text      = '${data['proteinTargetG']   ?? ''}';
        _carbCtrl.text         = '${data['carbTargetG']      ?? ''}';
        _fatCtrl.text          = '${data['fatTargetG']       ?? ''}';
        _activityIdx           = (data['activityLevel'] as num?)?.toInt() ?? 2;
        _ratePerWeek           = (data['ratePerWeek'] as num?)?.toDouble() ?? 0.5;
        _loaded = true;
      });
    });
  }

  @override
  void dispose() {
    _weightCtrl.dispose(); _targetWeightCtrl.dispose();
    _calCtrl.dispose(); _stepCtrl.dispose();
    _waterCtrl.dispose(); _phase1BudgetCtrl.dispose(); _phase2BudgetCtrl.dispose();
    _proteinCtrl.dispose(); _carbCtrl.dispose(); _fatCtrl.dispose();
    super.dispose();
  }

  /// Full goal-timeline + macro calculator.
  /// Uses Mifflin-St Jeor TDEE, then applies a precise daily surplus/deficit
  /// derived from the chosen weekly rate (1 kg body mass ≈ 7700 kcal).
  void _calculateMacros() {
    final targetKg  = double.tryParse(_targetWeightCtrl.text);
    final currentKg = double.tryParse(_weightCtrl.text);

    if (targetKg == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Enter a target weight first'),
        backgroundColor: C.amber,
      ));
      return;
    }

    // ── BMR (Mifflin-St Jeor) on TARGET weight ───────────
    final heightCm = (_profile['heightCm'] as num?)?.toDouble() ?? 170.0;
    final age      = (_profile['age']      as num?)?.toInt()    ?? 25;
    final isMale   = (_profile['gender'] as String? ?? 'male').toLowerCase() != 'female';
    final bmr = isMale
        ? (10 * targetKg) + (6.25 * heightCm) - (5 * age) + 5
        : (10 * targetKg) + (6.25 * heightCm) - (5 * age) - 161;
    final tdee = bmr * _activityFactors[_activityIdx];

    // ── Determine mode and weight delta ─────────────────
    final double diff = (currentKg != null) ? (targetKg - currentKg) : 0;
    final String mode = diff > 0.5 ? 'gain' : diff < -0.5 ? 'loss' : 'maintain';

    // ── Daily calorie adjustment from rate per week ───────
    // 1 kg body fat ≈ 7700 kcal; so weekly rate × 7700 / 7 = daily delta
    final double dailyDelta = _ratePerWeek * 7700 / 7; // always positive
    double calTarget;
    if (mode == 'gain') {
      calTarget = tdee + dailyDelta;
    } else if (mode == 'loss') {
      calTarget = tdee - dailyDelta;
    } else {
      calTarget = tdee; // maintenance
    }
    calTarget = calTarget.clamp(1200, 5000);

    // ── Days to goal ──────────────────────────────
    final int days = mode == 'maintain'
        ? 0
        : ((diff.abs() / _ratePerWeek) * 7).ceil();

    // ── Macros: high-protein split ────────────────────
    // Gain: 30% P / 45% C / 25% F  |  Loss: 35% P / 40% C / 25% F
    final pPct = mode == 'loss' ? 0.35 : 0.30;
    final cPct = mode == 'loss' ? 0.40 : 0.45;
    final fPct = 0.25;
    final proteinG = (calTarget * pPct / 4).roundToDouble();
    final carbG    = (calTarget * cPct / 4).roundToDouble();
    final fatG     = (calTarget * fPct / 9).roundToDouble();
    final waterMl  = (targetKg * 35).roundToDouble();

    setState(() {
      _tdee         = tdee;
      _daysToGoal   = days;
      _goalMode     = mode;
      _calCtrl.text     = calTarget.round().toString();
      _proteinCtrl.text = proteinG.round().toString();
      _carbCtrl.text    = carbG.round().toString();
      _fatCtrl.text     = fatG.round().toString();
      _waterCtrl.text   = waterMl.round().toString();
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final updates = <String, dynamic>{
        ..._profile,
        'activityLevel': _activityIdx,
        'ratePerWeek'  : _ratePerWeek,
        if (_weightCtrl.text.isNotEmpty)       'weightKg'       : double.tryParse(_weightCtrl.text)       ?? _profile['weightKg'],
        if (_targetWeightCtrl.text.isNotEmpty) 'targetWeightKg' : double.tryParse(_targetWeightCtrl.text) ?? _profile['targetWeightKg'],
        if (_calCtrl.text.isNotEmpty)          'calorieTarget'  : int.tryParse(_calCtrl.text)              ?? _profile['calorieTarget'],
        if (_stepCtrl.text.isNotEmpty)         'stepTarget'     : int.tryParse(_stepCtrl.text)             ?? _profile['stepTarget'],
        if (_waterCtrl.text.isNotEmpty)        'waterTargetMl'  : double.tryParse(_waterCtrl.text)         ?? _profile['waterTargetMl'],
        if (_phase1BudgetCtrl.text.isNotEmpty) 'phase1Budget'   : double.tryParse(_phase1BudgetCtrl.text)  ?? _profile['phase1Budget'],
        if (_phase2BudgetCtrl.text.isNotEmpty) 'phase2Budget'   : double.tryParse(_phase2BudgetCtrl.text)  ?? _profile['phase2Budget'],
        'monthlyBudget': (double.tryParse(_phase1BudgetCtrl.text) ?? _profile['phase1Budget'] ?? 1500) + (double.tryParse(_phase2BudgetCtrl.text) ?? _profile['phase2Budget'] ?? 1500),
        if (_proteinCtrl.text.isNotEmpty)      'proteinTargetG' : double.tryParse(_proteinCtrl.text)       ?? _profile['proteinTargetG'],
        if (_carbCtrl.text.isNotEmpty)         'carbTargetG'    : double.tryParse(_carbCtrl.text)          ?? _profile['carbTargetG'],
        if (_fatCtrl.text.isNotEmpty)          'fatTargetG'     : double.tryParse(_fatCtrl.text)           ?? _profile['fatTargetG'],
      };
      await FirebaseService.saveProfile(updates);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Profile updated ✓'),
          backgroundColor: Color(0xFF1E7E34),
          duration: Duration(seconds: 2),
        ));
        Navigator.pop(context);
      }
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

  @override
  Widget build(BuildContext context) {
    final name = _profile['name'] as String?
        ?? FirebaseService.currentUser?.displayName ?? 'Crew';
    final email = FirebaseService.currentUser?.email ?? '';
    final initials = name.trim().isEmpty ? 'CR'
        : name.trim().split(' ').take(2).map((w) => w[0].toUpperCase()).join();

    return Container(
      height: MediaQuery.of(context).size.height * 0.95,
      decoration: const BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: Column(children: [
        Container(
          margin: const EdgeInsets.symmetric(vertical: 12),
          width: 36, height: 3,
          decoration: BoxDecoration(color: C.dim, borderRadius: BorderRadius.circular(2)),
        ),
        Expanded(child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text('CREW PROFILE', style: F.orb(size: 15, color: C.orange)),
              GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: C.raised, border: Border.all(color: C.border),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text('✕', style: F.raj(size: 11, weight: FontWeight.w700, color: C.muted)),
                ),
              ),
            ]),
            const SizedBox(height: 20),

            Row(children: [
              Container(
                width: 54, height: 54,
                decoration: BoxDecoration(
                  shape: BoxShape.circle, color: C.orange,
                  border: Border.all(color: C.orangeD, width: 3),
                ),
                alignment: Alignment.center,
                child: Text(initials, style: F.orb(size: 18, color: Colors.white)),
              ),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: F.raj(size: 16, weight: FontWeight.w700, color: C.text)),
                const SizedBox(height: 2),
                Text(email, style: F.mono(size: 9, color: C.muted), overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                const StatusBadge('NOMINAL'),
              ])),
            ]),
            const SectorDivider(),

            // ── Target weight + macro calculator ───────────
            const LTPLabel('Target Weight & Macro Calculator'),
            const SizedBox(height: 4),
            Text('Set your target weight then tap CALCULATE to auto-fill calories & macros.',
                style: F.raj(size: 10, color: C.muted)),
            const SizedBox(height: 12),

            if (!_loaded)
              const Center(child: Padding(
                padding: EdgeInsets.all(20),
                child: CircularProgressIndicator(color: C.orange),
              ))
            else ...[

              // Current + Target weight side by side
              Row(children: [
                Expanded(child: _EditField(label: 'CURRENT WEIGHT (KG)', ctrl: _weightCtrl, hint: '70.0', unit: 'kg')),
                const SizedBox(width: 10),
                Expanded(child: _EditField(label: 'TARGET WEIGHT (KG)', ctrl: _targetWeightCtrl, hint: '65.0', unit: 'kg')),
              ]),
              const SizedBox(height: 12),

              // Activity level selector
              Text('ACTIVITY LEVEL', style: F.raj(size: 8, weight: FontWeight.w700, color: C.muted)),
              const SizedBox(height: 6),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: List.generate(_activityLabels.length, (i) {
                    final active = _activityIdx == i;
                    return GestureDetector(
                      onTap: () => setState(() => _activityIdx = i),
                      child: Container(
                        margin: const EdgeInsets.only(right: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: active ? C.orange : C.raised,
                          border: Border.all(color: active ? C.orange : C.border),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(_activityLabels[i],
                            style: F.raj(size: 9, weight: FontWeight.w700,
                                color: active ? Colors.white : C.muted)),
                      ),
                    );
                  }),
                ),
              ),
              const SizedBox(height: 10),

              // ── Goal timeline section ─────────────────────
              const SizedBox(height: 12),
              Text('RATE OF CHANGE', style: F.raj(size: 8, weight: FontWeight.w700, color: C.muted)),
              const SizedBox(height: 4),
              Text('How many kg to gain or lose per week?',
                  style: F.raj(size: 10, color: C.muted)),
              const SizedBox(height: 8),
              Row(
                children: _rateOptions.map((r) {
                  final sel = _ratePerWeek == r;
                  return Expanded(child: GestureDetector(
                    onTap: () => setState(() => _ratePerWeek = r),
                    child: Container(
                      margin: const EdgeInsets.only(right: 6),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: sel ? C.orange : C.raised,
                        border: Border.all(color: sel ? C.orange : C.border),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      alignment: Alignment.center,
                      child: Text('${r}kg',
                          style: F.mono(size: 10, weight: FontWeight.w700,
                              color: sel ? Colors.white : C.muted)),
                    ),
                  ));
                }).toList(),
              ),
              const SizedBox(height: 10),

              // ── Live days-to-goal preview ─────────────────
              Builder(builder: (ctx) {
                final tKg = double.tryParse(_targetWeightCtrl.text);
                final cKg = double.tryParse(_weightCtrl.text);
                if (tKg == null || cKg == null) return const SizedBox.shrink();
                final diff = (tKg - cKg).abs();
                if (diff < 0.1) {
                  return Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: C.green.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: C.green.withValues(alpha: 0.3)),
                    ),
                    child: Row(children: [
                      const Icon(Icons.check_circle_outline, color: C.green, size: 16),
                      const SizedBox(width: 8),
                      Text('Already at goal weight — maintaining!',
                          style: F.raj(size: 11, weight: FontWeight.w700, color: C.green)),
                    ]),
                  );
                }
                final days = ((diff / _ratePerWeek) * 7).ceil();
                final weeks = (days / 7).ceil();
                final targetDate = DateTime.now().add(Duration(days: days));
                const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
                final dateStr = '${targetDate.day} ${months[targetDate.month - 1]} ${targetDate.year}';
                final isGain = tKg > cKg;
                return Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: C.raised,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: isGain ? C.green.withValues(alpha: 0.4) : C.amber.withValues(alpha: 0.4)),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Icon(isGain ? Icons.trending_up : Icons.trending_down,
                          color: isGain ? C.green : C.amber, size: 16),
                      const SizedBox(width: 6),
                      Text(isGain ? 'LEAN BULK' : 'FAT LOSS',
                          style: F.raj(size: 9, weight: FontWeight.w700,
                              color: isGain ? C.green : C.amber)),
                    ]),
                    const SizedBox(height: 8),
                    Row(children: [
                      _GoalStat('$days', 'DAYS'),
                      _vDivider(),
                      _GoalStat('$weeks', 'WEEKS'),
                      _vDivider(),
                      _GoalStat(dateStr, 'TARGET DATE'),
                    ]),
                    const SizedBox(height: 8),
                    Text(
                      '${diff.toStringAsFixed(1)} kg at $_ratePerWeek kg/wk · '
                      '${(diff.abs() / _ratePerWeek).toStringAsFixed(1)} weeks',
                      style: F.mono(size: 8, color: C.muted),
                    ),
                  ]),
                );
              }),
              const SizedBox(height: 10),

              // Calculate button
              GestureDetector(
                onTap: _calculateMacros,
                child: Container(
                  width: double.infinity, padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: C.orange,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  alignment: Alignment.center,
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    const Icon(Icons.bolt, color: Colors.white, size: 16),
                    const SizedBox(width: 8),
                    Text('CALCULATE GOAL PLAN & MACROS',
                        style: F.raj(size: 11, weight: FontWeight.w700, color: Colors.white)),
                  ]),
                ),
              ),

              // ── Result card (shown after calculation) ─────
              if (_daysToGoal != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: C.raised,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: C.orange.withValues(alpha: 0.5)),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      const Icon(Icons.flag_outlined, color: C.orange, size: 14),
                      const SizedBox(width: 6),
                      Text('GOAL PLAN CALCULATED',
                          style: F.raj(size: 10, weight: FontWeight.w700, color: C.orange)),
                    ]),
                    const SizedBox(height: 10),
                    Row(children: [
                      _GoalStat(_goalMode == 'maintain' ? '—' : '$_daysToGoal', 'DAYS'),
                      _vDivider(),
                      _GoalStat('${_ratePerWeek}kg', 'PER WEEK'),
                      _vDivider(),
                      _GoalStat('${_tdee?.round()}', 'TDEE KCAL'),
                    ]),
                    const SizedBox(height: 10),
                    Row(children: [
                      Expanded(child: _MacroResult('PROTEIN', _proteinCtrl.text, 'g', C.protBlue)),
                      const SizedBox(width: 6),
                      Expanded(child: _MacroResult('CARBS', _carbCtrl.text, 'g', C.carbGreen)),
                      const SizedBox(width: 6),
                      Expanded(child: _MacroResult('FAT', _fatCtrl.text, 'g', C.fatAmber)),
                      const SizedBox(width: 6),
                      Expanded(child: _MacroResult('KCAL', _calCtrl.text, '', C.orange)),
                    ]),
                    const SizedBox(height: 8),
                    Text(
                      _goalMode == 'maintain'
                          ? 'Maintaining weight — eating at TDEE.'
                          : _goalMode == 'gain'
                              ? 'Surplus of ${(_ratePerWeek * 7700 / 7).round()} kcal/day above TDEE.'
                              : 'Deficit of ${(_ratePerWeek * 7700 / 7).round()} kcal/day below TDEE.',
                      style: F.mono(size: 8, color: C.muted),
                    ),
                  ]),
                ),
              ],
              const SizedBox(height: 16),
              const SectorDivider(),

              // ── Manual targets ───────────────────────────
              const LTPLabel('Targets (edit or use calculated values)'),
              const SizedBox(height: 12),

              Row(children: [
                Expanded(child: _EditField(label: 'CALORIE TARGET', ctrl: _calCtrl, hint: '2000', unit: 'kcal')),
                const SizedBox(width: 10),
                Expanded(child: _EditField(label: 'STEP GOAL', ctrl: _stepCtrl, hint: '10000', unit: 'steps')),
              ]),
              const SizedBox(height: 10),
              _EditField(label: 'WATER TARGET (ML)', ctrl: _waterCtrl, hint: '2450', unit: 'ml'),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: _EditField(label: 'PROTEIN (G)', ctrl: _proteinCtrl, hint: '154', unit: 'g')),
                const SizedBox(width: 8),
                Expanded(child: _EditField(label: 'CARBS (G)', ctrl: _carbCtrl, hint: '250', unit: 'g')),
                const SizedBox(width: 8),
                Expanded(child: _EditField(label: 'FAT (G)', ctrl: _fatCtrl, hint: '56', unit: 'g')),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: _EditField(label: 'PHASE 1 BUDGET', ctrl: _phase1BudgetCtrl, hint: '1500', unit: '₹', prefix: true)),
                const SizedBox(width: 8),
                Expanded(child: _EditField(label: 'PHASE 2 BUDGET', ctrl: _phase2BudgetCtrl, hint: '1500', unit: '₹', prefix: true)),
              ]),
              const SizedBox(height: 20),

              // Save button
              GestureDetector(
                onTap: _saving ? null : _save,
                child: Container(
                  width: double.infinity, padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: C.orange, borderRadius: BorderRadius.circular(8)),
                  alignment: Alignment.center,
                  child: _saving
                      ? const SizedBox(width: 18, height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Text('SAVE PROFILE',
                          style: F.raj(size: 13, weight: FontWeight.w700, color: Colors.white)),
                ),
              ),
            ],

            const SectorDivider(),
            const LTPLabel('Data Uplink'),
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(color: C.raised, borderRadius: BorderRadius.circular(8)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Text('● ', style: F.raj(size: 9, color: C.green)),
                  Text('CONNECTED · GOOGLE ACCOUNT SYNCED', style: F.raj(size: 11, color: C.text)),
                ]),
                const SizedBox(height: 4),
                Text(email, style: F.mono(size: 9, color: C.muted)),
                const SizedBox(height: 12),
                GestureDetector(
                  onTap: () async {
                    await FirebaseService.signOut();
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      border: Border.all(color: C.red),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text('SIGN OUT', style: F.raj(size: 11, weight: FontWeight.w700, color: C.red)),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 20),
            Center(child: Text('LIFETRACK PRO · BUILD 1.0.0 · MAY 2026',
                style: F.mono(size: 8, color: C.dim))),
          ]),
        )),
      ]),
    );
  }
}

// ─── Editable field widget ────────────────────────────────────
class _EditField extends StatelessWidget {
  final String label, hint, unit;
  final TextEditingController ctrl;
  final bool prefix;
  const _EditField({
    required this.label, required this.ctrl,
    required this.hint, required this.unit, this.prefix = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: F.raj(size: 8, weight: FontWeight.w700, color: C.muted)),
      const SizedBox(height: 5),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: C.raised, border: Border.all(color: C.border),
          borderRadius: BorderRadius.circular(7),
        ),
        child: TextField(
          controller: ctrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: F.mono(size: 13, color: C.text),
          decoration: InputDecoration(
            border: InputBorder.none, hintText: hint,
            hintStyle: F.mono(size: 13, color: C.dim), isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 7),
            prefixText: prefix ? '$unit ' : null,
            prefixStyle: F.mono(size: 13, color: C.muted),
            suffixText: prefix ? null : unit,
            suffixStyle: F.raj(size: 9, color: C.muted),
          ),
        ),
      ),
    ]);
  }
}

// ─── Goal stat cell ───────────────────────────────────────────
class _GoalStat extends StatelessWidget {
  final String value, label;
  const _GoalStat(this.value, this.label);

  @override
  Widget build(BuildContext context) {
    return Expanded(child: Column(children: [
      Text(value,
          style: F.mono(size: 12, weight: FontWeight.w700, color: C.text),
          textAlign: TextAlign.center),
      const SizedBox(height: 2),
      Text(label,
          style: F.raj(size: 7, weight: FontWeight.w700, color: C.muted),
          textAlign: TextAlign.center),
    ]));
  }
}

// ─── Vertical divider for stat rows ──────────────────────────
Widget _vDivider() => Container(width: 1, height: 30, color: C.border,
    margin: const EdgeInsets.symmetric(horizontal: 4));

// ─── Macro result tile ────────────────────────────────────────
class _MacroResult extends StatelessWidget {
  final String label, value, unit;
  final Color color;
  const _MacroResult(this.label, this.value, this.unit, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border(top: BorderSide(color: color, width: 2)),
      ),
      child: Column(children: [
        Text('$value$unit',
            style: F.mono(size: 11, weight: FontWeight.w700, color: color),
            textAlign: TextAlign.center),
        const SizedBox(height: 2),
        Text(label,
            style: F.raj(size: 7, weight: FontWeight.w700, color: C.muted),
            textAlign: TextAlign.center),
      ]),
    );
  }
}
