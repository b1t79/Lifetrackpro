import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../app_shell.dart' show stepNotifier;
import '../theme.dart';
import '../widgets/primitives.dart';
import '../services/firebase_service.dart';

/// TelemetryScreen now receives pedometer state from AppShell (via stepNotifier)
/// so steps are tracked regardless of which tab is active.
class TelemetryScreen extends StatefulWidget {
  final bool permGranted;
  final bool sensorError;
  final String walkStatus;
  const TelemetryScreen({
    super.key,
    required this.permGranted,
    required this.sensorError,
    required this.walkStatus,
  });
  @override
  State<TelemetryScreen> createState() => _TelemetryScreenState();
}

class _TelemetryScreenState extends State<TelemetryScreen> {
  List<Map<String, dynamic>> _weekData    = [];
  bool                       _loadingWeek = true;

  @override
  void initState() {
    super.initState();
    _loadWeek();
  }

  Future<void> _loadWeek() async {
    final data = await FirebaseService.getLast7DaysTelemetry();
    if (mounted) setState(() { _weekData = data; _loadingWeek = false; });
  }

  String _todayLabel() {
    final now = DateTime.now();
    const m = ['JAN','FEB','MAR','APR','MAY','JUN','JUL','AUG','SEP','OCT','NOV','DEC'];
    return '${now.day} ${m[now.month - 1]} ${now.year}';
  }

  String _fmt(int n) => n.toString()
      .replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},');

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: stepNotifier,
      builder: (context, _) {
        return StreamBuilder<DocumentSnapshot>(
          stream: FirebaseService.profileStream,
          builder: (context, profileSnap) {
            final profile = (profileSnap.data?.data() as Map<String, dynamic>?)?['profile']
                as Map<String, dynamic>? ?? {};
            final stepTarget  = (profile['stepTarget']  as num?)?.toInt()    ?? 10000;
            final waterTarget = (profile['waterTargetMl'] as num?)?.toDouble() ?? 2730;
            final weightKg    = (profile['weightKg']    as num?)?.toDouble()  ?? 70;

            return StreamBuilder<DocumentSnapshot>(
              stream: FirebaseService.todayTelemetry,
              builder: (context, snap) {
                final data = snap.data?.data() as Map<String, dynamic>? ?? {};

                // Live steps from app-level notifier (updated regardless of tab)
                final steps       = widget.permGranted && !widget.sensorError
                    ? stepNotifier.steps
                    : (data['steps'] as num?)?.toInt() ?? 0;
                final hydrationMl = (data['hydrationMl'] as num?)?.toDouble() ?? 0;

                final distKm     = steps * 0.000762;
                final burned     = (steps * 0.04).toInt();
                final activeMins = (steps / 100).toInt();
                final pct        = (steps / stepTarget).clamp(0.0, 1.0);
                final badge      = steps >= stepTarget ? 'NOMINAL'
                    : steps >= stepTarget * 0.6 ? 'CAUTION' : 'REDLINE';
                final waterLeft  = (waterTarget - hydrationMl).clamp(0, waterTarget);

                return Scaffold(
                  backgroundColor: C.surface,
                  body: SafeArea(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [

                          // ── Header ─────────────────────────────
                          Text('TELEMETRY', style: F.orb(size: 21, color: C.orange)),
                          const SizedBox(height: 2),
                          Row(children: [
                            Text('${_todayLabel()} · SENSOR ',
                                style: F.mono(size: 9, color: C.muted)),
                            Text(
                              widget.sensorError ? '● ERROR'
                              : widget.permGranted ? '● ACTIVE'
                                                   : '● NO PERMISSION',
                              style: F.mono(size: 9,
                                  color: (!widget.permGranted || widget.sensorError)
                                      ? C.red : C.green),
                            ),
                            if (widget.permGranted && !widget.sensorError) ...[
                              const SizedBox(width: 8),
                              Text(
                                widget.walkStatus == 'walking' ? '🚶 WALKING' : '⏸ STOPPED',
                                style: F.raj(size: 9,
                                    color: widget.walkStatus == 'walking' ? C.orange : C.muted),
                              ),
                            ],
                          ]),
                          const SizedBox(height: 14),

                          // ── Permission banner ───────────────────
                          if (!widget.permGranted)
                            Container(
                              margin: const EdgeInsets.only(bottom: 16),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: C.amber.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: C.amber),
                              ),
                              child: Row(children: [
                                const Icon(Icons.directions_walk, color: C.amber, size: 20),
                                const SizedBox(width: 10),
                                Expanded(child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Step Counting Disabled',
                                        style: F.raj(size: 12,
                                            weight: FontWeight.w700, color: C.amber)),
                                    Text('Grant Activity Recognition in phone Settings → Apps → LifeTrack Pro.',
                                        style: F.raj(size: 10, color: C.muted)),
                                  ],
                                )),
                              ]),
                            ),

                          // ── Hero step count ─────────────────────
                          Center(child: Column(children: [
                            Text(_fmt(steps), style: F.orb(size: 54, color: C.orange)),
                            const SizedBox(height: 4),
                            Text('/ $stepTarget STEPS TARGET',
                                style: F.raj(size: 13, color: C.muted)),
                            const SizedBox(height: 14),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(2),
                              child: SizedBox(
                                width: 220, height: 3,
                                child: LinearProgressIndicator(
                                  value: pct,
                                  backgroundColor: C.raised,
                                  valueColor: const AlwaysStoppedAnimation<Color>(C.orange),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            StatusBadge(badge),
                          ])),
                          const SizedBox(height: 20),

                          // ── Stat tiles ──────────────────────────
                          Row(children: [
                            _StatTile('DISTANCE', '${distKm.toStringAsFixed(1)} KM'),
                            const SizedBox(width: 8),
                            _StatTile('BURNED', '$burned KCAL'),
                            const SizedBox(width: 8),
                            _StatTile('ACTIVE', '$activeMins MIN'),
                          ]),
                          const SizedBox(height: 12),

                          // ── Accuracy note (condensed — no USB paragraph) ─
                          LTPCard(child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const LTPLabel('Step Accuracy'),
                              const SizedBox(height: 6),
                              Text(
                                'Hardware step-counter chip (same as Google Fit). '
                                'Accuracy ±2–5%. Distance: 76.2 cm stride. '
                                'Calories: ~0.04 kcal/step.',
                                style: F.raj(size: 10, color: C.muted),
                              ),
                            ],
                          )),

                          // ── 7-Day bar chart ─────────────────────
                          LTPCard(child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const LTPLabel('7-Day Sector Log'),
                              const SizedBox(height: 8),
                              _loadingWeek
                                  ? const Center(child: Padding(
                                      padding: EdgeInsets.all(16),
                                      child: CircularProgressIndicator(color: C.orange)))
                                  : _WeekBars(
                                      weekData  : _weekData,
                                      stepTarget: stepTarget,
                                      liveSteps : steps,
                                    ),
                              const SizedBox(height: 4),
                              Text('── $stepTarget step target',
                                  style: F.mono(size: 7, color: C.amber)),
                            ],
                          )),

                          // ── Hydration ───────────────────────────
                          LTPCard(child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const LTPLabel('Hydration Status'),
                              Row(children: [
                                ArcRing(
                                  value: hydrationMl, max: waterTarget,
                                  color: C.cyan, size: 80, stroke: 8,
                                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                                    Text(
                                      hydrationMl >= 1000
                                          ? '${(hydrationMl / 1000).toStringAsFixed(1)}L'
                                          : '${hydrationMl.toInt()}ml',
                                      style: F.mono(size: 10,
                                          weight: FontWeight.w700, color: C.cyan),
                                    ),
                                    Text('/ ${(waterTarget / 1000).toStringAsFixed(1)}L',
                                        style: F.raj(size: 8, color: C.muted)),
                                  ]),
                                ),
                                const SizedBox(width: 14),
                                Expanded(child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('${waterLeft.toInt()} ml left',
                                        style: F.mono(size: 13, weight: FontWeight.w700, color: C.text)),
                                    const SizedBox(height: 3),
                                    Text('Target: ${waterTarget.toInt()} ml/day',
                                        style: F.raj(size: 10, color: C.muted)),
                                    const SizedBox(height: 1),
                                    Text('${weightKg.toInt()} kg × 35 ml/kg',
                                        style: F.mono(size: 9, color: C.dim)),
                                  ],
                                )),
                              ]),
                              const SizedBox(height: 12),
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: [50, 150, 250, 350, 500].map((ml) => Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: _HydroBtn(ml: ml),
                                  )).toList(),
                                ),
                              ),
                            ],
                          )),
                        ],
                      ),
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}

// ── 7-Day bar chart ──────────────────────────────────────────
class _WeekBars extends StatelessWidget {
  final List<Map<String, dynamic>> weekData;
  final int stepTarget;
  final int liveSteps;
  const _WeekBars({required this.weekData, required this.stepTarget, required this.liveSteps});

  @override
  Widget build(BuildContext context) {
    final bars = List<Map<String, dynamic>>.from(weekData);
    if (bars.isNotEmpty) {
      bars[bars.length - 1] = {...bars.last, 'steps': liveSteps};
    }
    final maxSteps = bars.isEmpty
        ? stepTarget.toDouble()
        : bars.map((d) => (d['steps'] as int).toDouble())
              .reduce((a, b) => a > b ? a : b)
              .clamp(stepTarget.toDouble(), double.infinity);
    const barH = 60.0;

    return Column(mainAxisSize: MainAxisSize.min, children: [
      Stack(clipBehavior: Clip.none, children: [
        SizedBox(
          height: barH,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: List.generate(bars.length, (i) {
              final d      = bars[i];
              final s      = (d['steps'] as int).toDouble();
              final isToday = i == bars.length - 1;
              final met    = s >= stepTarget;
              final h      = ((s / maxSteps) * barH).clamp(4.0, barH);
              return Expanded(child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Container(
                  height: h,
                  decoration: BoxDecoration(
                    color: isToday ? C.orange
                        : met ? C.orange.withValues(alpha: 0.35) : C.raised,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                    border: met && !isToday
                        ? Border.all(color: C.orangeD, width: 1) : null,
                  ),
                ),
              ));
            }),
          ),
        ),
        Positioned(
          bottom: (stepTarget / maxSteps * barH).clamp(0.0, barH),
          left: 0, right: 0,
          child: Container(height: 1, color: C.amber.withValues(alpha: 0.6)),
        ),
      ]),
      const SizedBox(height: 4),
      Row(children: List.generate(bars.length, (i) {
        final d       = bars[i];
        final isToday = i == bars.length - 1;
        final day     = d['day'] as DateTime;
        const short   = ['M','T','W','T','F','S','S'];
        return Expanded(child: Center(
          child: Text(short[day.weekday - 1],
            style: F.raj(size: 8, weight: FontWeight.w700,
                color: isToday ? C.orange : C.dim)),
        ));
      })),
    ]);
  }
}

// ── Hydration button ─────────────────────────────────────────
class _HydroBtn extends StatefulWidget {
  final int ml;
  const _HydroBtn({required this.ml});
  @override
  State<_HydroBtn> createState() => _HydroBtnState();
}
class _HydroBtnState extends State<_HydroBtn> {
  bool _loading = false;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _loading ? null : () async {
        setState(() => _loading = true);
        await FirebaseService.addHydration(widget.ml.toDouble());
        if (mounted) setState(() => _loading = false);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          border: Border.all(color: C.cyan), borderRadius: BorderRadius.circular(6)),
        child: _loading
            ? const SizedBox(width: 14, height: 14,
                child: CircularProgressIndicator(strokeWidth: 1.5, color: C.cyan))
            : Text('+${widget.ml}ml',
                style: F.raj(size: 9, weight: FontWeight.w700, color: C.cyan)),
      ),
    );
  }
}

// ── Stat tile ────────────────────────────────────────────────
class _StatTile extends StatelessWidget {
  final String label, value;
  const _StatTile(this.label, this.value);
  @override
  Widget build(BuildContext context) {
    return Expanded(child: Container(
      padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
      decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(8)),
      child: Column(children: [
        Text(value, style: F.mono(size: 12, weight: FontWeight.w700, color: C.text)),
        const SizedBox(height: 4),
        Text(label, style: F.raj(size: 8, weight: FontWeight.w700, color: C.muted)),
      ]),
    ));
  }
}
