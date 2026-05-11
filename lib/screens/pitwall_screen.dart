import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../app_shell.dart' show stepNotifier;
import '../theme.dart';
import '../widgets/primitives.dart';
import '../services/firebase_service.dart';

class PitwallScreen extends StatelessWidget {
  final VoidCallback onProfile;
  const PitwallScreen({super.key, required this.onProfile});

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'GOOD MORNING';
    if (h < 17) return 'GOOD AFTERNOON';
    return 'GOOD EVENING';
  }

  String _todayLabel() {
    final now = DateTime.now();
    const months = ['JAN','FEB','MAR','APR','MAY','JUN','JUL','AUG','SEP','OCT','NOV','DEC'];
    final startOfYear = DateTime(now.year, 1, 1);
    final dayOfYear = now.difference(startOfYear).inDays + 1;
    return '${now.day} ${months[now.month - 1]} ${now.year} · DAY $dayOfYear';
  }

  @override
  Widget build(BuildContext context) {
    // Rebuild when live steps change
    return AnimatedBuilder(
      animation: stepNotifier,
      builder: (context, _) {
        return StreamBuilder<DocumentSnapshot>(
          stream: FirebaseService.profileStream,
          builder: (context, profileSnap) {
            final profile = (profileSnap.data?.data() as Map<String, dynamic>?)?['profile']
                as Map<String, dynamic>? ?? {};
            final name = profile['name'] as String?
                ?? FirebaseService.currentUser?.displayName ?? 'CREW';
            final initials = name.trim().isEmpty ? 'CR'
                : name.trim().split(' ').take(2).map((w) => w[0].toUpperCase()).join();
            final calorieTarget = (profile['calorieTarget'] as num?)?.toInt()    ?? 2000;
            final waterTargetMl = (profile['waterTargetMl'] as num?)?.toDouble() ?? 2730;
            final proteinTarget = (profile['proteinTargetG'] as num?)?.toDouble() ?? 154;
            final carbTarget    = (profile['carbTargetG']    as num?)?.toDouble() ?? 280;
            final fatTarget     = (profile['fatTargetG']     as num?)?.toDouble() ?? 56;
            final monthlyBudget = (profile['monthlyBudget']  as num?)?.toDouble() ?? 3000;
            final stepTarget    = (profile['stepTarget']     as num?)?.toInt()    ?? 10000;

            return Scaffold(
              backgroundColor: C.surface,
              body: SafeArea(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [

                      // ── Header ───────────────────────────────
                      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        Text('PITWALL', style: F.orb(size: 21, color: C.orange)),
                        GestureDetector(
                          onTap: onProfile,
                          child: Container(
                            width: 38, height: 38,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle, color: C.orange,
                              border: Border.all(color: C.orangeD, width: 2),
                            ),
                            alignment: Alignment.center,
                            child: Text(initials, style: F.orb(size: 12, color: Colors.white)),
                          ),
                        ),
                      ]),
                      const SizedBox(height: 2),
                      Text(_todayLabel(), style: F.mono(size: 9, color: C.muted)),
                      Text(_greeting(), style: F.raj(size: 12, weight: FontWeight.w700, color: C.orange)),
                      const SizedBox(height: 16),

                      // ── Fuel Status (live meals) ──────────────
                      StreamBuilder<QuerySnapshot>(
                        stream: FirebaseService.todayMeals,
                        builder: (context, snap) {
                          final docs = snap.data?.docs ?? [];
                          double totalKcal = 0, totalP = 0, totalC = 0, totalF = 0;
                          for (final d in docs) {
                            final m = d.data() as Map<String, dynamic>;
                            totalKcal += (m['kcal'] as num?)?.toDouble() ?? 0;
                            totalP    += (m['protein'] as num?)?.toDouble() ?? 0;
                            totalC    += (m['carbs'] as num?)?.toDouble() ?? 0;
                            totalF    += (m['fat'] as num?)?.toDouble() ?? 0;
                          }
                          final remaining = (calorieTarget - totalKcal).clamp(0, calorieTarget);
                          final pct = totalKcal / calorieTarget;
                          final badge = pct > 1.0 ? 'REDLINE' : pct > 0.8 ? 'CAUTION' : 'NOMINAL';

                          return LTPCard(child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                const LTPLabel('Fuel Status'),
                                StatusBadge(badge),
                              ]),
                              Row(children: [
                                ArcRing(
                                  value: totalKcal, max: calorieTarget.toDouble(),
                                  color: C.orange, size: 90, stroke: 9,
                                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                                    Text(totalKcal.toInt().toString(),
                                        style: F.orb(size: 13, color: C.orange)),
                                    Text('/ $calorieTarget',
                                        style: F.raj(size: 7, color: C.muted)),
                                    Text('kcal', style: F.raj(size: 7, color: C.muted)),
                                  ]),
                                ),
                                const SizedBox(width: 14),
                                Expanded(child: Column(children: [
                                  MacroBar(label: 'Protein', value: totalP, max: proteinTarget, color: C.protBlue),
                                  const SizedBox(height: 8),
                                  MacroBar(label: 'Carbs',   value: totalC, max: carbTarget,    color: C.carbGreen),
                                  const SizedBox(height: 8),
                                  MacroBar(label: 'Fat',     value: totalF, max: fatTarget,     color: C.fatAmber),
                                ])),
                              ]),
                              const SizedBox(height: 10),
                              Text(
                                '${remaining.toInt()} kcal remaining  ·  ${docs.length} meals logged',
                                style: F.raj(size: 11, weight: FontWeight.w600, color: C.muted),
                              ),
                            ],
                          ));
                        },
                      ),

                      // ── Telemetry + Hydration (live) ──────────
                      StreamBuilder<DocumentSnapshot>(
                        stream: FirebaseService.todayTelemetry,
                        builder: (context, snap) {
                          final data = snap.data?.data() as Map<String, dynamic>? ?? {};
                          // Use app-level notifier for live steps
                          final liveSteps   = stepNotifier.steps;
                          final firestoreSteps = (data['steps'] as num?)?.toInt() ?? 0;
                          // Show whichever is greater (live always wins once counting starts)
                          final steps = liveSteps > 0 ? liveSteps : firestoreSteps;
                          final hydrationMl = (data['hydrationMl'] as num?)?.toDouble() ?? 0;
                          final distKm  = steps * 0.000762;
                          final burned  = (steps * 0.04).toInt();
                          final stepPct = (steps / stepTarget).clamp(0.0, 1.0);

                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Steps card
                              Expanded(child: LTPCard(marginBottom: 0, child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const LTPLabel('Steps'),
                                  Center(child: Column(children: [
                                    ArcRing(
                                      value: steps.toDouble(), max: stepTarget.toDouble(),
                                      color: C.orange, size: 74, stroke: 7,
                                      child: Text(
                                        steps >= 1000
                                            ? '${(steps / 1000).toStringAsFixed(1)}K'
                                            : steps.toString(),
                                        style: F.mono(size: 10, weight: FontWeight.w700, color: C.orange),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text('/ $stepTarget', style: F.raj(size: 10, color: C.muted)),
                                    const SizedBox(height: 2),
                                    Text('${distKm.toStringAsFixed(1)} km',
                                        style: F.mono(size: 9, color: C.text)),
                                    Text('$burned kcal',
                                        style: F.mono(size: 9, color: C.muted)),
                                    const SizedBox(height: 6),
                                    // Mini progress bar
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(2),
                                      child: SizedBox(
                                        width: 60, height: 2,
                                        child: LinearProgressIndicator(
                                          value: stepPct,
                                          backgroundColor: C.raised,
                                          valueColor: const AlwaysStoppedAnimation<Color>(C.orange),
                                        ),
                                      ),
                                    ),
                                  ])),
                                ],
                              ))),
                              const SizedBox(width: 10),
                              // Hydration card
                              Expanded(child: LTPCard(marginBottom: 0, child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const LTPLabel('Hydration'),
                                  Center(child: Column(children: [
                                    ArcRing(
                                      value: hydrationMl, max: waterTargetMl,
                                      color: C.cyan, size: 74, stroke: 7,
                                      child: Text(
                                        hydrationMl >= 1000
                                            ? '${(hydrationMl / 1000).toStringAsFixed(1)}L'
                                            : '${hydrationMl.toInt()}ml',
                                        style: F.mono(size: 9, weight: FontWeight.w700, color: C.cyan),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text('/ ${(waterTargetMl / 1000).toStringAsFixed(1)} L',
                                        style: F.raj(size: 10, color: C.muted)),
                                    const SizedBox(height: 4),
                                    Wrap(
                                      alignment: WrapAlignment.center,
                                      spacing: 4,
                                      runSpacing: 4,
                                      children: const [
                                        _HydroBtn(ml: 50),
                                        _HydroBtn(ml: 150),
                                        _HydroBtn(ml: 250),
                                      ],
                                    ),
                                  ])),
                                ],
                              ))),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 10),

                      // ── Budget summary (live) ─────────────────
                      StreamBuilder<QuerySnapshot>(
                        stream: FirebaseService.allTransactions,
                        builder: (context, snap) {
                          final docs = snap.data?.docs ?? [];
                          double totalSpent = 0;
                          for (final d in docs) {
                            final t = d.data() as Map<String, dynamic>;
                            totalSpent += (t['amount'] as num?)?.toDouble() ?? 0;
                          }
                          final now = DateTime.now();
                          final daysInMonth  = DateUtils.getDaysInMonth(now.year, now.month);
                          final dayOfMonth   = now.day;
                          final runway       = monthlyBudget - totalSpent;
                          final expectedSpend = monthlyBudget / daysInMonth * dayOfMonth;
                          final pace         = totalSpent - expectedSpend;
                          final pct          = (totalSpent / monthlyBudget).clamp(0.0, 1.0);
                          final badge        = pct > 1.0 ? 'REDLINE' : pct > 0.8 ? 'CAUTION' : 'NOMINAL';

                          // Combined monthly allocation
                          return LTPCard(child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                const LTPLabel('Ops Budget'),
                                StatusBadge(badge),
                              ]),
                              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                RichText(text: TextSpan(children: [
                                  TextSpan(text: '₹${totalSpent.toStringAsFixed(0)} ',
                                      style: F.mono(size: 15, weight: FontWeight.w700, color: C.text)),
                                  TextSpan(text: 'spent', style: F.raj(size: 10, color: C.muted)),
                                ])),
                                Text('₹${runway.toStringAsFixed(0)} LEFT',
                                    style: F.mono(size: 13, weight: FontWeight.w600,
                                        color: runway < 0 ? C.red : C.green)),
                              ]),
                              const SizedBox(height: 6),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(3),
                                child: LinearProgressIndicator(
                                  value: pct, minHeight: 6,
                                  backgroundColor: C.raised,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    pct > 1.0 ? C.red : pct > 0.8 ? C.amber : C.orange),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'DAY $dayOfMonth/$daysInMonth · ${pace > 0 ? '▲ ₹${pace.toStringAsFixed(0)} over pace' : '▼ ₹${(-pace).toStringAsFixed(0)} under pace'}',
                                style: F.raj(size: 11, weight: FontWeight.w600,
                                    color: pace > 0 ? C.amber : C.green),
                              ),
                              const SizedBox(height: 8),
                              // Monthly combined bar
                              Row(children: [
                                Expanded(child: _PhaseMini(
                                  label: 'MONTHLY COMBINED',
                                  spent: totalSpent, alloc: monthlyBudget,
                                  active: true,
                                )),
                              ]),
                            ],
                          ));
                        },
                      ),

                      // ── Today's events (live) ─────────────────
                      StreamBuilder<QuerySnapshot>(
                        stream: FirebaseService.upcomingEvents,
                        builder: (context, snap) {
                          final today = FirebaseService.todayKey;
                          final docs = (snap.data?.docs ?? [])
                              .where((d) {
                                final e = d.data() as Map<String, dynamic>;
                                return (e['date'] as String?) == today;
                              }).toList();

                          return LTPCard(child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const LTPLabel("Today's Flight Plan"),
                              if (docs.isEmpty)
                                Text('No events filed for today.',
                                    style: F.raj(size: 12, color: C.muted))
                              else
                                SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Row(children: docs.map((d) {
                                    final e = d.data() as Map<String, dynamic>;
                                    final colorVal = e['color'] as int?;
                                    final color = colorVal != null ? Color(colorVal) : C.orange;
                                    return Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: _AgendaChip(
                                        e['emoji'] as String? ?? '📋',
                                        e['title'] as String? ?? '',
                                        e['time'] as String? ?? '',
                                        color,
                                      ),
                                    );
                                  }).toList()),
                                ),
                            ],
                          ));
                        },
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

// ── Phase mini bar for pitwall budget card ────────────────────
class _PhaseMini extends StatelessWidget {
  final String label;
  final double spent, alloc;
  final bool active;
  const _PhaseMini({required this.label, required this.spent, required this.alloc, required this.active});

  @override
  Widget build(BuildContext context) {
    final pct = alloc > 0 ? (spent / alloc).clamp(0.0, 1.0) : 0.0;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(label, style: F.raj(size: 9, weight: FontWeight.w700,
            color: active ? C.orange : C.muted)),
        Text('₹${spent.toStringAsFixed(0)}',
            style: F.mono(size: 9, color: active ? C.text : C.dim)),
      ]),
      const SizedBox(height: 4),
      ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: LinearProgressIndicator(
          value: pct, minHeight: 4,
          backgroundColor: C.raised,
          valueColor: AlwaysStoppedAnimation<Color>(active ? C.orange : C.dim),
        ),
      ),
      const SizedBox(height: 2),
      Text('/ ₹${alloc.toStringAsFixed(0)}',
          style: F.raj(size: 8, color: C.dim)),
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
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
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

// ── Agenda chip ───────────────────────────────────────────────
class _AgendaChip extends StatelessWidget {
  final String emoji, title, time;
  final Color color;
  const _AgendaChip(this.emoji, this.title, this.time, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 110, padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: C.raised, borderRadius: BorderRadius.circular(7),
        border: Border(left: BorderSide(color: color, width: 2)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(emoji, style: const TextStyle(fontSize: 14)),
        const SizedBox(height: 4),
        Text(title, style: F.raj(size: 11, weight: FontWeight.w700, color: C.text),
            overflow: TextOverflow.ellipsis),
        const SizedBox(height: 3),
        Text(time, style: F.mono(size: 9, color: C.muted)),
      ]),
    );
  }
}
