import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../theme.dart';
import '../widgets/primitives.dart';
import '../services/firebase_service.dart';

class OpsBudgetScreen extends StatefulWidget {
  final VoidCallback onAddSpend;
  const OpsBudgetScreen({super.key, required this.onAddSpend});
  @override
  State<OpsBudgetScreen> createState() => _OpsBudgetScreenState();
}

class _OpsBudgetScreenState extends State<OpsBudgetScreen> {
  String _tab = 'current'; // 'current' | 'log'
  String? _expandedMonth;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseService.profileStream,
      builder: (context, profileSnap) {
        final profile = (profileSnap.data?.data() as Map<String, dynamic>?)?['profile']
            as Map<String, dynamic>? ?? {};
        final monthlyBudget = (profile['monthlyBudget'] as num?)?.toDouble() ?? 3000;

        return StreamBuilder<QuerySnapshot>(
          stream: FirebaseService.allTransactions,
          builder: (context, txSnap) {
            final docs = txSnap.data?.docs ?? [];

            // ── Aggregate totals ──────────────────────────
            double totalSpent = 0;
            for (final d in docs) {
              final t = d.data() as Map<String, dynamic>;
              totalSpent += (t['amount'] as num?)?.toDouble() ?? 0;
            }
            final runway     = monthlyBudget - totalSpent;
            final now        = DateTime.now();
            final daysInMonth = DateUtils.getDaysInMonth(now.year, now.month);
            final dayOfMonth  = now.day;

            // Category totals for breakdown
            final catTotals = <String, double>{};
            final catEmojis = <String, String>{};
            for (final d in docs) {
              final t = d.data() as Map<String, dynamic>;
              final cat   = t['category'] as String? ?? 'Other';
              final emoji = t['emoji'] as String? ?? '⚙️';
              final amt   = (t['amount'] as num?)?.toDouble() ?? 0;
              catTotals[cat] = (catTotals[cat] ?? 0) + amt;
              catEmojis[cat] = emoji;
            }

            // Group transactions by date for the comms log
            final byDate = <String, List<QueryDocumentSnapshot>>{};
            for (final d in docs) {
              final t    = d.data() as Map<String, dynamic>;
              final date = t['date'] as String? ?? FirebaseService.todayKey;
              byDate.putIfAbsent(date, () => []).add(d);
            }
            final sortedDates = byDate.keys.toList()..sort((a, b) => b.compareTo(a));

            return Scaffold(
              backgroundColor: C.surface,
              body: SafeArea(
                child: Column(children: [
                  // ── Header ──────────────────────────────
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        Text('OPS BUDGET', style: F.orb(size: 21, color: C.orange)),
                        LTPBtn('+ LOG SPEND', onTap: widget.onAddSpend),
                      ]),
                      const SizedBox(height: 2),
                      Text(
                        '${_monthName(now.month).toUpperCase()} ${now.year} · DAY $dayOfMonth OF $daysInMonth',
                        style: F.mono(size: 9, color: C.muted),
                      ),
                      const SizedBox(height: 12),
                      // Tab switcher
                      Row(children: [
                        _TabBtn('CURRENT MONTH', _tab == 'current', () => setState(() => _tab = 'current')),
                        const SizedBox(width: 8),
                        _TabBtn('FLIGHT LOG', _tab == 'log', () => setState(() => _tab = 'log')),
                      ]),
                      const SizedBox(height: 12),
                    ]),
                  ),

                  Expanded(child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: _tab == 'current'
                        ? _CurrentMonth(
                            docs: docs,
                            monthlyBudget: monthlyBudget,
                            totalSpent: totalSpent,
                            runway: runway,
                            dayOfMonth: dayOfMonth,
                            daysInMonth: daysInMonth,
                            catTotals: catTotals,
                            catEmojis: catEmojis,
                            sortedDates: sortedDates,
                            byDate: byDate,
                          )
                        : _FlightLog(monthlyBudget: monthlyBudget),
                  )),
                ]),
              ),
            );
          },
        );
      },
    );
  }
}

// ── CURRENT MONTH VIEW ───────────────────────────────────────
class _CurrentMonth extends StatelessWidget {
  final List<QueryDocumentSnapshot> docs;
  final double monthlyBudget, totalSpent, runway;
  final int dayOfMonth, daysInMonth;
  final Map<String, double> catTotals;
  final Map<String, String> catEmojis;
  final List<String> sortedDates;
  final Map<String, List<QueryDocumentSnapshot>> byDate;

  const _CurrentMonth({
    required this.docs,
    required this.monthlyBudget,
    required this.totalSpent,
    required this.runway,
    required this.dayOfMonth,
    required this.daysInMonth,
    required this.catTotals,
    required this.catEmojis,
    required this.sortedDates,
    required this.byDate,
  });

  @override
  Widget build(BuildContext context) {
    final pct           = (totalSpent / monthlyBudget).clamp(0.0, 1.0);
    final expectedSpend = monthlyBudget / daysInMonth * dayOfMonth;
    final pace          = totalSpent - expectedSpend;
    final barColor      = pct > 1.0 ? C.red : pct > 0.8 ? C.amber : C.orange;
    final badge         = pct > 1.0 ? 'REDLINE' : pct > 0.8 ? 'CAUTION' : 'NOMINAL';

    // Phase split: days 1-15 = Phase 1, days 16-end = Phase 2
    double p1Spent = 0, p2Spent = 0;
    for (final d in docs) {
      final t   = d.data() as Map<String, dynamic>;
      final date = t['date'] as String? ?? '';
      final amt  = (t['amount'] as num?)?.toDouble() ?? 0;
      try {
        final day = int.parse(date.split('-')[2]);
        if (day <= 15) { p1Spent += amt; } else { p2Spent += amt; }
      } catch (_) { p1Spent += amt; }
    }
    final phaseAlloc = monthlyBudget / 2;
    final isP1       = dayOfMonth <= 15;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // ── Overview card ───────────────────────────────
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: C.raised, borderRadius: BorderRadius.circular(10),
          border: Border.all(color: C.border),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text('Monthly Combined', style: F.raj(size: 9, weight: FontWeight.w700, color: C.muted)),
            StatusBadge(badge),
          ]),
          const SizedBox(height: 8),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            RichText(text: TextSpan(children: [
              TextSpan(text: '₹${totalSpent.toStringAsFixed(0)} ',
                  style: F.mono(size: 18, weight: FontWeight.w700, color: C.text)),
              TextSpan(text: 'of ₹${monthlyBudget.toStringAsFixed(0)}',
                  style: F.raj(size: 10, color: C.muted)),
            ])),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('RUNWAY', style: F.raj(size: 8, weight: FontWeight.w700, color: C.muted)),
              Text('₹${runway.toStringAsFixed(0)}',
                  style: F.mono(size: 16, weight: FontWeight.w700,
                      color: runway < 0 ? C.red : C.green)),
            ]),
          ]),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: pct, minHeight: 7,
              backgroundColor: C.overlay,
              valueColor: AlwaysStoppedAnimation<Color>(barColor),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'DAY $dayOfMonth/$daysInMonth · EXPECTED ₹${expectedSpend.toStringAsFixed(0)} · '
            '${pace > 0 ? '▲ ₹${pace.toStringAsFixed(0)} AHEAD' : '▼ ₹${(-pace).toStringAsFixed(0)} UNDER'} OF PACE',
            style: F.mono(size: 8, color: pace > 0 ? C.amber : C.green),
          ),
          const SizedBox(height: 12),

          // ── Phase breakdown ──────────────────────────
          Text('PHASE BREAKDOWN', style: F.raj(size: 8, weight: FontWeight.w700, color: C.muted)),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: _PhaseCard(
              label: 'PHASE 1',
              dateRange: '1 – 15',
              spent: p1Spent,
              alloc: phaseAlloc,
              active: isP1,
              done: !isP1,
            )),
            const SizedBox(width: 8),
            Expanded(child: _PhaseCard(
              label: 'PHASE 2',
              dateRange: '16 – $daysInMonth',
              spent: p2Spent,
              alloc: phaseAlloc,
              active: !isP1,
              done: false,
            )),
          ]),
        ]),
      ),
      const SizedBox(height: 12),

      // Category breakdown
      if (catTotals.isNotEmpty) LTPCard(child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LTPLabel('Sector Breakdown'),
          ...catTotals.entries.toList().asMap().entries.map((entry) {
            final i   = entry.key;
            final cat = entry.value.key;
            final amt = entry.value.value;
            final isLast = i == catTotals.length - 1;
            final catColors = {
              'Meals': C.orange, 'Pantry': C.protBlue, 'Produce': C.carbGreen,
              'Transport': C.cyan, 'Health': C.green, 'Entertain': C.purple, 'Other': C.dim,
            };
            final color = catColors[cat] ?? C.dim;
            return Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text('${catEmojis[cat] ?? '⚙️'} $cat',
                      style: F.raj(size: 11, color: C.text)),
                  Text('₹${amt.toStringAsFixed(0)}',
                      style: F.mono(size: 11, weight: FontWeight.w700, color: C.text)),
                ]),
                const SizedBox(height: 5),
                Row(children: [
                  Expanded(child: ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: totalSpent > 0 ? (amt / totalSpent).clamp(0.0, 1.0) : 0,
                      minHeight: 4,
                      backgroundColor: C.raised,
                      valueColor: AlwaysStoppedAnimation<Color>(color),
                    ),
                  )),
                  const SizedBox(width: 8),
                  Text(
                    '${totalSpent > 0 ? (amt / totalSpent * 100).round() : 0}%',
                    style: F.mono(size: 8, color: C.muted),
                  ),
                ]),
              ]),
            );
          }),
        ],
      )),

      // Transaction log
      if (sortedDates.isNotEmpty) ...[
        const LTPLabel('Comms Log'),
        ...sortedDates.map((date) {
          final items = byDate[date]!;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Text(_formatDateKey(date), style: F.mono(size: 9, color: C.muted)),
              const SizedBox(width: 8),
              Expanded(child: Container(height: 1, color: C.border)),
            ]),
            const SizedBox(height: 6),
            ...items.map((doc) {
              final t = doc.data() as Map<String, dynamic>;
              return Dismissible(
                key: Key(doc.id),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 16),
                  margin: const EdgeInsets.only(bottom: 5),
                  decoration: BoxDecoration(
                    color: C.red.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text('DELETE', style: F.raj(size: 10, weight: FontWeight.w700, color: C.red)),
                ),
                onDismissed: (_) => FirebaseService.deleteTransaction(doc.id),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 5),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(color: C.raised, borderRadius: BorderRadius.circular(7)),
                  child: Row(children: [
                    Text(t['emoji'] as String? ?? '⚙️',
                        style: const TextStyle(fontSize: 15)),
                    const SizedBox(width: 10),
                    Expanded(child: Text(
                      t['description'] as String? ?? t['category'] as String? ?? '',
                      style: F.raj(size: 11, color: C.text),
                      overflow: TextOverflow.ellipsis,
                    )),
                    Text('₹${(t['amount'] as num?)?.toStringAsFixed(0) ?? '0'}',
                        style: F.mono(size: 11, weight: FontWeight.w700, color: C.text)),
                  ]),
                ),
              );
            }),
            const SizedBox(height: 10),
          ]);
        }),
      ] else if (catTotals.isEmpty)
        Container(
          padding: const EdgeInsets.all(24),
          alignment: Alignment.center,
          child: Text('No transactions logged yet.\nTap + LOG SPEND to add one.',
              textAlign: TextAlign.center,
              style: F.raj(size: 12, color: C.muted)),
        ),
    ]);
  }
}

// ── FLIGHT LOG (historical months) ───────────────────────────
class _FlightLog extends StatefulWidget {
  final double monthlyBudget;
  const _FlightLog({required this.monthlyBudget});
  @override
  State<_FlightLog> createState() => _FlightLogState();
}

class _FlightLogState extends State<_FlightLog> {
  String? _expandedMonth;

  @override
  Widget build(BuildContext context) {
    // Read ALL budget collections across months
    // We use a collection group query approach via user's budget subcollections
    return StreamBuilder<QuerySnapshot>(
      // This stream covers the current month's transactions
      stream: FirebaseService.allTransactions,
      builder: (context, snap) {
        final currentDocs = snap.data?.docs ?? [];
        double currentTotal = 0;
        for (final d in currentDocs) {
          final t = d.data() as Map<String, dynamic>;
          currentTotal += (t['amount'] as num?)?.toDouble() ?? 0;
        }

        final now = DateTime.now();
        // Build month list: current + 5 prior months
        final months = List.generate(6, (i) {
          final d = DateTime(now.year, now.month - i, 1);
          return {'year': d.year, 'month': d.month};
        });

        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // All-time overview (current month data only for now)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: C.raised, borderRadius: BorderRadius.circular(10),
              border: Border.all(color: C.border),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('ALL-TIME OVERVIEW', style: F.raj(size: 9, weight: FontWeight.w700, color: C.muted)),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: _StatCell('₹${currentTotal.toStringAsFixed(0)}', 'THIS MONTH', C.text)),
                Container(width: 1, height: 36, color: C.border),
                Expanded(child: _StatCell('${now.month}', 'MONTHS TRACKED', C.orange)),
                Container(width: 1, height: 36, color: C.border),
                Expanded(child: _StatCell('2', 'PHASES TOTAL', C.text)),
              ]),
            ]),
          ),
          const SizedBox(height: 16),

          const LTPLabel('MONTHLY FLIGHT LOG'),
          Text('Tap a month to expand · swipe transactions to delete',
              style: F.raj(size: 10, color: C.muted)),
          const SizedBox(height: 12),

          // Current month (expanded by default, uses live data)
          _MonthCard(
            year: now.year,
            month: now.month,
            budget: widget.monthlyBudget,
            isCurrent: true,
            isExpanded: _expandedMonth == '${now.year}-${now.month}' || _expandedMonth == null,
            onTap: () => setState(() {
              final key = '${now.year}-${now.month}';
              _expandedMonth = _expandedMonth == key ? '__none__' : key;
            }),
            docs: currentDocs,
          ),
          const SizedBox(height: 8),

          // Prior months — placeholder cards (show ₹0 until historical data exists)
          ...months.skip(1).map((m) {
            final key = '${m['year']}-${m['month']}';
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _MonthCard(
                year: m['year']!,
                month: m['month']!,
                budget: widget.monthlyBudget,
                isCurrent: false,
                isExpanded: _expandedMonth == key,
                onTap: () => setState(() {
                  _expandedMonth = _expandedMonth == key ? '__none__' : key;
                }),
                docs: const [], // Historical months need separate queries — see note below
              ),
            );
          }),

          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: C.raised, borderRadius: BorderRadius.circular(8),
              border: Border(left: BorderSide(color: C.cyan, width: 3)),
            ),
            child: Text(
              'Historical months show current month data for now. '
              'Past months will populate automatically as you use the app month-over-month.',
              style: F.raj(size: 10, color: C.muted),
            ),
          ),
        ]);
      },
    );
  }
}

class _MonthCard extends StatelessWidget {
  final int year, month;
  final double budget;
  final bool isCurrent, isExpanded;
  final VoidCallback onTap;
  final List<QueryDocumentSnapshot> docs;

  const _MonthCard({
    required this.year,
    required this.month,
    required this.budget,
    required this.isCurrent,
    required this.isExpanded,
    required this.onTap,
    required this.docs,
  });

  @override
  Widget build(BuildContext context) {
    double totalSpent = 0;
    for (final d in docs) {
      final t = d.data() as Map<String, dynamic>;
      totalSpent += (t['amount'] as num?)?.toDouble() ?? 0;
    }
    final pct      = (totalSpent / budget).clamp(0.0, 1.0);
    final barColor = pct > 1.0 ? C.red : pct > 0.8 ? C.amber : C.orange;

    // Group by date
    final byDate = <String, List<QueryDocumentSnapshot>>{};
    for (final d in docs) {
      final t    = d.data() as Map<String, dynamic>;
      final date = t['date'] as String? ?? '';
      byDate.putIfAbsent(date, () => []).add(d);
    }
    final sortedDates = byDate.keys.toList()..sort((a, b) => b.compareTo(a));

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: C.raised,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: isCurrent ? C.orange : C.border),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Row(children: [
                  Text(
                    '${_monthName(month).toUpperCase()} $year',
                    style: F.orb(size: 14, color: isCurrent ? C.orange : C.text),
                  ),
                  if (isCurrent) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0x1A00E676),
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: Text('● CURRENT', style: F.raj(size: 7, weight: FontWeight.w700, color: C.green)),
                    ),
                  ],
                ]),
                Icon(isExpanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                    color: C.muted, size: 18),
              ]),
              const SizedBox(height: 8),
              // Phase mini bars
              Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('P1', style: F.raj(size: 7, color: C.muted)),
                  const SizedBox(height: 3),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: pct, minHeight: 4,
                      backgroundColor: C.overlay,
                      valueColor: AlwaysStoppedAnimation<Color>(barColor),
                    ),
                  ),
                ])),
                const SizedBox(width: 8),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('P2', style: F.raj(size: 7, color: C.muted)),
                  const SizedBox(height: 3),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: 0, minHeight: 4,
                      backgroundColor: C.overlay,
                      valueColor: AlwaysStoppedAnimation<Color>(C.dim),
                    ),
                  ),
                ])),
              ]),
              const SizedBox(height: 8),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text('₹${totalSpent.toStringAsFixed(0)} spent',
                    style: F.mono(size: 11, weight: FontWeight.w700, color: C.text)),
                Text('/ ₹${budget.toStringAsFixed(0)}',
                    style: F.raj(size: 10, color: C.muted)),
              ]),
            ]),
          ),

          if (isExpanded && docs.isNotEmpty) ...[
            Container(height: 1, color: C.border),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                // 3-stat strip
                Row(children: [
                  Expanded(child: _StatCell(
                      '₹${totalSpent.toStringAsFixed(0)}', 'TOTAL SPENT', C.text)),
                  Container(width: 1, height: 36, color: C.border),
                  Expanded(child: _StatCell(
                      '₹${(budget - totalSpent).toStringAsFixed(0)}', 'REMAINING', C.green)),
                  Container(width: 1, height: 36, color: C.border),
                  Expanded(child: _StatCell(
                      '₹${budget.toStringAsFixed(0)}', 'ALLOCATED', C.text)),
                ]),
                const SizedBox(height: 14),

                // Phase rows
                _PhaseRow(label: 'PHASE 1', status: 'ACTIVE',
                    spent: totalSpent, total: budget / 2, isActive: true),
                const SizedBox(height: 6),
                _PhaseRow(label: 'PHASE 2', status: 'UPCOMING',
                    spent: 0, total: budget / 2, isActive: false),
                const SizedBox(height: 14),

                // Transactions
                ...sortedDates.map((date) {
                  final items = byDate[date]!;
                  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Text(_formatDateKey(date), style: F.mono(size: 9, color: C.muted)),
                      const SizedBox(width: 8),
                      Expanded(child: Container(height: 1, color: C.border)),
                    ]),
                    const SizedBox(height: 6),
                    ...items.map((doc) {
                      final t = doc.data() as Map<String, dynamic>;
                      return Dismissible(
                        key: Key(doc.id),
                        direction: DismissDirection.endToStart,
                        background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 16),
                          margin: const EdgeInsets.only(bottom: 5),
                          decoration: BoxDecoration(
                            color: C.red.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Text('DELETE',
                              style: F.raj(size: 10, weight: FontWeight.w700, color: C.red)),
                        ),
                        onDismissed: (_) => FirebaseService.deleteTransaction(doc.id),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 5),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          decoration: BoxDecoration(
                              color: C.surface, borderRadius: BorderRadius.circular(7)),
                          child: Row(children: [
                            Text(t['emoji'] as String? ?? '⚙️',
                                style: const TextStyle(fontSize: 15)),
                            const SizedBox(width: 10),
                            Expanded(child: Text(
                              t['description'] as String? ?? t['category'] as String? ?? '',
                              style: F.raj(size: 11, color: C.text),
                              overflow: TextOverflow.ellipsis,
                            )),
                            Text(
                              '₹${(t['amount'] as num?)?.toStringAsFixed(0) ?? '0'}',
                              style: F.mono(size: 11, weight: FontWeight.w700, color: C.text),
                            ),
                          ]),
                        ),
                      );
                    }),
                    const SizedBox(height: 10),
                  ]);
                }),
              ]),
            ),
          ] else if (isExpanded && docs.isEmpty)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Center(child: Text('No transactions for this month.',
                  style: F.raj(size: 11, color: C.muted))),
            ),
        ]),
      ),
    );
  }
}

class _PhaseRow extends StatelessWidget {
  final String label, status;
  final double spent, total;
  final bool isActive;
  const _PhaseRow({
    required this.label, required this.status,
    required this.spent, required this.total, required this.isActive,
  });

  @override
  Widget build(BuildContext context) {
    final pct = total > 0 ? (spent / total).clamp(0.0, 1.0) : 0.0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: C.surface, borderRadius: BorderRadius.circular(8),
        border: Border.all(color: isActive ? C.orange.withOpacity(0.4) : C.border),
      ),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(label,
                style: F.orb(size: 10, color: isActive ? C.orange : C.muted,
                    weight: FontWeight.w700)),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: isActive ? const Color(0x1A00E676) : C.raised,
                borderRadius: BorderRadius.circular(3),
              ),
              child: Text('● $status',
                  style: F.raj(size: 7, weight: FontWeight.w700,
                      color: isActive ? C.green : C.dim)),
            ),
          ]),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: pct, minHeight: 3,
              backgroundColor: C.raised,
              valueColor: AlwaysStoppedAnimation<Color>(isActive ? C.orange : C.dim),
            ),
          ),
        ])),
        const SizedBox(width: 12),
        Text('₹${spent.toStringAsFixed(0)} / ₹${total.toStringAsFixed(0)}',
            style: F.mono(size: 10, color: C.muted)),
        const SizedBox(width: 6),
        Icon(Icons.chevron_right, color: C.dim, size: 16),
      ]),
    );
  }
}

class _StatCell extends StatelessWidget {
  final String value, label;
  final Color color;
  const _StatCell(this.value, this.label, this.color);

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Text(value, style: F.mono(size: 13, weight: FontWeight.w700, color: color)),
      const SizedBox(height: 3),
      Text(label, style: F.raj(size: 7, weight: FontWeight.w700, color: C.muted),
          textAlign: TextAlign.center),
    ]);
  }
}

class _TabBtn extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  const _TabBtn(this.label, this.active, this.onTap);

  @override
  Widget build(BuildContext context) {
    return Expanded(child: GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: active ? C.orange : C.raised,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: active ? C.orange : C.border),
        ),
        alignment: Alignment.center,
        child: Text(label,
            style: F.raj(size: 10, weight: FontWeight.w700,
                color: active ? Colors.white : C.muted)),
      ),
    ));
  }
}

// ── Phase card widget for current month view ─────────────────
class _PhaseCard extends StatelessWidget {
  final String label, dateRange;
  final double spent, alloc;
  final bool active, done;
  const _PhaseCard({
    required this.label, required this.dateRange,
    required this.spent, required this.alloc,
    required this.active, required this.done,
  });

  @override
  Widget build(BuildContext context) {
    final pct  = alloc > 0 ? (spent / alloc).clamp(0.0, 1.0) : 0.0;
    final over = spent > alloc;
    final color = over ? C.red : active ? C.orange : done ? C.green : C.dim;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: C.overlay,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: active ? C.orange : C.border),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(label, style: F.orb(size: 9, color: active ? C.orange : C.muted)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: active
                  ? const Color(0x1AFF5800)
                  : done ? const Color(0x1A00E676) : C.raised,
              borderRadius: BorderRadius.circular(3),
            ),
            child: Text(
              active ? '● ACTIVE' : done ? '✓ DONE' : '● UPCOMING',
              style: F.raj(size: 7, weight: FontWeight.w700,
                  color: active ? C.orange : done ? C.green : C.dim),
            ),
          ),
        ]),
        const SizedBox(height: 2),
        Text(dateRange, style: F.mono(size: 8, color: C.muted)),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
            value: pct, minHeight: 4,
            backgroundColor: C.raised,
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
        const SizedBox(height: 4),
        Text('₹${spent.toStringAsFixed(0)} / ₹${alloc.toStringAsFixed(0)}',
            style: F.mono(size: 9, weight: FontWeight.w700, color: color)),
      ]),
    );
  }
}

// ── Helpers ───────────────────────────────────────────────────
String _monthName(int m) => const [
  '', 'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December'
][m];

String _formatDateKey(String key) {
  // key format: YYYY-MM-DD
  try {
    final parts = key.split('-');
    const months = ['','JAN','FEB','MAR','APR','MAY','JUN','JUL','AUG','SEP','OCT','NOV','DEC'];
    return '${int.parse(parts[2])} ${months[int.parse(parts[1])]}';
  } catch (_) {
    return key;
  }
}
