import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../theme.dart';
import '../widgets/primitives.dart';
import '../widgets/sheets.dart';
import '../services/firebase_service.dart';

class FuelLoadScreen extends StatelessWidget {
  final VoidCallback onAddMeal;
  const FuelLoadScreen({super.key, required this.onAddMeal});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseService.profileStream,
      builder: (context, profileSnap) {
        final profile = (profileSnap.data?.data() as Map<String, dynamic>?)?['profile']
            as Map<String, dynamic>? ?? {};
        final calorieTarget = (profile['calorieTarget'] as num?)?.toInt() ?? 2000;
        final proteinTarget = (profile['proteinTargetG'] as num?)?.toDouble() ?? 154;
        final carbTarget    = (profile['carbTargetG'] as num?)?.toDouble() ?? 280;
        final fatTarget     = (profile['fatTargetG'] as num?)?.toDouble() ?? 56;

        return StreamBuilder<QuerySnapshot>(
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

            // Rapid log presets — sourced from "Daily Meals and Thali Macros"
            final rapid = [
              // ── Fixed Meals ──────────────────────────────────────────────
              {'emoji': '🥛', 'name': 'Whey Shake',        'kcal': 563,  'p': 28.4, 'c': 33.0, 'f': 29.5},
              {'emoji': '🍫', 'name': 'Choco Oats',         'kcal': 422,  'p': 17.7, 'c': 41.7, 'f': 18.8},
              {'emoji': '🥦', 'name': 'Broccoli Cheese',    'kcal': 244,  'p': 8.4,  'c': 15.4, 'f': 16.0},
              {'emoji': '🍝', 'name': 'WW Pasta',           'kcal': 496,  'p': 18.0, 'c': 70.4, 'f': 16.9},
              {'emoji': '🍛', 'name': 'Paneer Rice',        'kcal': 1173, 'p': 51.8, 'c': 98.4, 'f': 65.9},
              {'emoji': '🫕', 'name': 'Soya Khichdi',       'kcal': 571,  'p': 36.3, 'c': 91.8, 'f': 7.9},
              // ── Khichdi + Dahi ───────────────────────────────────────────
              {'emoji': '🥣', 'name': 'Khichdi + Dahi',     'kcal': 958,  'p': 26.5, 'c': 118.0,'f': 42.5},
              // ── Thali Meals ───────────────────────────────────────────────
              {'emoji': '🌱', 'name': 'Thali (Sprouts)',     'kcal': 680,  'p': 25.0, 'c': 122.0,'f': 11.0},
              {'emoji': '🍲', 'name': 'Thali (Chole)',       'kcal': 849,  'p': 33.3, 'c': 144.0,'f': 14.9},
              {'emoji': '🧀', 'name': 'Thali (Matar Paneer)','kcal': 804,  'p': 33.1, 'c': 124.0,'f': 18.5},
              // ── Other / Snacks ────────────────────────────────────────────
              {'emoji': '🥪', 'name': 'Paneer Sandwich',    'kcal': 600,  'p': 20.0, 'c': 55.0, 'f': 34.0},
              {'emoji': '🍌', 'name': 'Banana (medium)',    'kcal': 105,  'p': 1.3,  'c': 27.0, 'f': 0.4},
              {'emoji': '🥜', 'name': 'PB (1 tsp)',         'kcal': 30,   'p': 0.9,  'c': 2.1,  'f': 2.0},
              {'emoji': '🍪', 'name': 'Choco Cookie (1pc)', 'kcal': 123,  'p': 0.8,  'c': 9.8,  'f': 3.5},
            ];

            final now = DateTime.now();
            final dateLabel = '${now.day} ${['','JAN','FEB','MAR','APR','MAY','JUN','JUL','AUG','SEP','OCT','NOV','DEC'][now.month]} ${now.year}';

            return Scaffold(
              backgroundColor: C.surface,
              body: SafeArea(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        Text('FUEL LOAD', style: F.orb(size: 21, color: C.orange)),
                        LTPBtn('+ LOG FUEL', onTap: onAddMeal),
                      ]),
                      const SizedBox(height: 2),
                      Text(dateLabel, style: F.mono(size: 9, color: C.muted)),
                      const SizedBox(height: 14),

                      // ── Calorie ring + macros (live) ────────
                      LTPCard(child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(children: [
                            ArcRing(
                              value: totalKcal, max: calorieTarget.toDouble(),
                              color: C.orange, size: 88, stroke: 9,
                              child: Column(mainAxisSize: MainAxisSize.min, children: [
                                Text(totalKcal.toInt().toString(),
                                    style: F.orb(size: 12, color: C.orange)),
                                Text('/ $calorieTarget kcal',
                                    style: F.raj(size: 7, color: C.muted)),
                              ]),
                            ),
                            const SizedBox(width: 14),
                            Expanded(child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('${remaining.toInt()} kcal remaining',
                                    style: F.mono(size: 10, color: C.muted)),
                                const SizedBox(height: 10),
                                Row(children: [
                                  _MacroTile('P', '${totalP.toInt()}g',
                                      '${proteinTarget.toInt()}g', C.protBlue),
                                  const SizedBox(width: 6),
                                  _MacroTile('C', '${totalC.toInt()}g',
                                      '${carbTarget.toInt()}g', C.carbGreen),
                                  const SizedBox(width: 6),
                                  _MacroTile('F', '${totalF.toInt()}g',
                                      '${fatTarget.toInt()}g', C.fatAmber),
                                ]),
                              ],
                            )),
                          ]),
                          const SectorDivider(),
                          MacroBar(label: 'Protein', value: totalP, max: proteinTarget, color: C.protBlue),
                          const SizedBox(height: 6),
                          MacroBar(label: 'Carbs', value: totalC, max: carbTarget, color: C.carbGreen),
                          const SizedBox(height: 6),
                          MacroBar(label: 'Fat', value: totalF, max: fatTarget, color: C.fatAmber),
                        ],
                      )),

                      // ── Rapid log (tapping logs a meal) ────
                      const LTPLabel('Rapid Log'),
                      SizedBox(
                        height: 110,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: rapid.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 8),
                          itemBuilder: (_, i) {
                            final r = rapid[i];
                            return _RapidCard(meal: r);
                          },
                        ),
                      ),
                      const SizedBox(height: 14),

                      // ── Today's logged meals (live, swipe to delete) ──
                      const LTPLabel("Today's Sessions"),
                      if (docs.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(20),
                          alignment: Alignment.center,
                          child: Text('No meals logged yet.\nTap + LOG FUEL to add one.',
                              textAlign: TextAlign.center,
                              style: F.raj(size: 12, color: C.muted)),
                        )
                      else
                        ...docs.map((doc) {
                          final m = doc.data() as Map<String, dynamic>;
                          return Dismissible(
                            key: Key(doc.id),
                            direction: DismissDirection.endToStart,
                            background: Container(
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.only(right: 16),
                              margin: const EdgeInsets.only(bottom: 8),
                              decoration: BoxDecoration(
                                color: C.red.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text('DELETE', style: F.raj(size: 10, weight: FontWeight.w700, color: C.red)),
                            ),
                            onDismissed: (_) => FirebaseService.deleteMeal(doc.id),
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                  color: C.raised, borderRadius: BorderRadius.circular(8)),
                              child: Row(children: [
                                Container(
                                  width: 36, height: 36,
                                  decoration: BoxDecoration(
                                      shape: BoxShape.circle, color: C.surface),
                                  alignment: Alignment.center,
                                  child: Text(m['emoji'] as String? ?? '🍽',
                                      style: const TextStyle(fontSize: 18)),
                                ),
                                const SizedBox(width: 11),
                                Expanded(child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(m['name'] as String? ?? '',
                                        style: F.raj(size: 12, weight: FontWeight.w700, color: C.text),
                                        overflow: TextOverflow.ellipsis),
                                    const SizedBox(height: 3),
                                    Text(
                                      'P ${((m['protein'] as num?)?.toDouble() ?? 0).toStringAsFixed(1)}g '
                                      '· C ${((m['carbs'] as num?)?.toDouble() ?? 0).toStringAsFixed(1)}g '
                                      '· F ${((m['fat'] as num?)?.toDouble() ?? 0).toStringAsFixed(1)}g',
                                      style: F.mono(size: 8, color: C.muted),
                                    ),
                                  ],
                                )),
                                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                                  Text('${(m['kcal'] as num?)?.toInt() ?? 0} kcal',
                                      style: F.mono(size: 12, weight: FontWeight.w700, color: C.orange)),
                                  Text(m['time'] as String? ?? '',
                                      style: F.mono(size: 8, color: C.muted)),
                                ]),
                                const SizedBox(width: 6),
                                GestureDetector(
                                  onTap: () => FirebaseService.deleteMeal(doc.id),
                                  child: Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: C.red.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Icon(Icons.delete_outline, color: C.red, size: 16),
                                  ),
                                ),
                              ]),
                            ),
                          );
                        }),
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

// Rapid log card — tapping it immediately logs to Firestore
class _RapidCard extends StatefulWidget {
  final Map<String, dynamic> meal;
  const _RapidCard({required this.meal});
  @override
  State<_RapidCard> createState() => _RapidCardState();
}

class _RapidCardState extends State<_RapidCard> {
  bool _logging = false;

  Future<void> _log() async {
    setState(() => _logging = true);
    try {
      final now = DateTime.now();
      await FirebaseService.logMeal({
        'name': widget.meal['name'],
        'emoji': widget.meal['emoji'],
        'kcal': widget.meal['kcal'],
        'protein': widget.meal['p'],
        'carbs': widget.meal['c'],
        'fat': widget.meal['f'],
        'time': '${now.hour.toString().padLeft(2,'0')}:${now.minute.toString().padLeft(2,'0')}',
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('${widget.meal['name']} logged ✓'),
          duration: const Duration(seconds: 2),
          backgroundColor: C.green,
        ));
      }
    } finally {
      if (mounted) setState(() => _logging = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _logging ? null : _log,
      child: Container(
        width: 76, padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: C.surface,
          border: Border.all(color: _logging ? C.orange : C.border),
          borderRadius: BorderRadius.circular(8),
        ),
        child: _logging
            ? const Center(child: SizedBox(width: 20, height: 20,
                child: CircularProgressIndicator(strokeWidth: 2, color: C.orange)))
            : Column(children: [
                Text(widget.meal['emoji'] as String, style: const TextStyle(fontSize: 20)),
                const SizedBox(height: 4),
                Text(widget.meal['name'] as String,
                    style: F.raj(size: 10, weight: FontWeight.w600, color: C.text),
                    textAlign: TextAlign.center, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Text('${widget.meal['kcal']} kcal', style: F.mono(size: 9, color: C.orange)),
              ]),
      ),
    );
  }
}

class _MacroTile extends StatelessWidget {
  final String label, value, max;
  final Color color;
  const _MacroTile(this.label, this.value, this.max, this.color);

  @override
  Widget build(BuildContext context) {
    return Expanded(child: Container(
      padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 5),
      decoration: BoxDecoration(
        color: C.raised, borderRadius: BorderRadius.circular(6),
        border: Border(top: BorderSide(color: color, width: 2)),
      ),
      child: Column(children: [
        Text(value, style: F.mono(size: 11, weight: FontWeight.w700, color: color)),
        const SizedBox(height: 1),
        Text('/ $max', style: F.raj(size: 7.5, color: C.muted)),
        const SizedBox(height: 3),
        Text(label, style: F.raj(size: 8, weight: FontWeight.w700, color: C.dim)),
      ]),
    ));
  }
}
