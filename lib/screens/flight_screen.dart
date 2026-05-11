import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../theme.dart';
import '../widgets/primitives.dart';
import '../services/firebase_service.dart';
import 'package:table_calendar/table_calendar.dart';
import 'phase_planner_screen.dart';

class FlightPlanScreen extends StatefulWidget {
  final VoidCallback onAddEvent;
  const FlightPlanScreen({super.key, required this.onAddEvent});
  @override
  State<FlightPlanScreen> createState() => _FlightPlanScreenState();
}

class _FlightPlanScreenState extends State<FlightPlanScreen> {
  String _filter = 'ALL';
  CalendarFormat _calendarFormat = CalendarFormat.week;
  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay;

  @override
  void initState() {
    super.initState();
    _selectedDay = _focusedDay;
    FirebaseService.syncGoogleCalendar();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    const months = ['','JAN','FEB','MAR','APR','MAY','JUN','JUL','AUG','SEP','OCT','NOV','DEC'];
    final dateLabel = '${_selectedDay?.day} ${months[_selectedDay?.month ?? 1]} ${_selectedDay?.year}';

    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseService.upcomingEvents,
      builder: (context, snap) {
        final allDocs = snap.data?.docs ?? [];

        // Filter to selected day's events
        final selectedKey = FirebaseService.dateKey(_selectedDay!);
        final todayDocs = allDocs.where((d) {
          final e = d.data() as Map<String, dynamic>;
          return (e['date'] as String?) == selectedKey;
        }).toList();

        // Apply type filter
        final filtered = _filter == 'ALL'
            ? todayDocs
            : todayDocs.where((d) {
                final e = d.data() as Map<String, dynamic>;
                return (e['type'] as String?) == _filter;
              }).toList();

        // Upcoming (future) events
        final upcomingDocs = allDocs.where((d) {
          final e = d.data() as Map<String, dynamic>;
          final date = e['date'] as String? ?? '';
          return date.compareTo(selectedKey) > 0;
        }).toList();

        // Today's expense total
        final todayExpenses = todayDocs.where((d) {
          final e = d.data() as Map<String, dynamic>;
          return (e['type'] as String?) == 'EXPENSE';
        }).toList();
        final expenseTotal = todayExpenses.fold<double>(0, (acc, d) {
          final e = d.data() as Map<String, dynamic>;
          return acc + ((e['amount'] as num?)?.toDouble() ?? 0);
        });
        final expenseDone = todayExpenses.where((d) {
          final e = d.data() as Map<String, dynamic>;
          return e['done'] == true;
        }).length;

        return Scaffold(
          backgroundColor: C.surface,
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Row(
                      children: [
                        Text('FLIGHT PLAN', style: F.orb(size: 21, color: C.orange)),
                        IconButton(
                          icon: const Icon(Icons.assignment_outlined, color: C.amber),
                          tooltip: 'Phase Planner',
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const PhasePlannerScreen()),
                          ),
                        ),
                      ],
                    ),
                    LTPBtn('+ FILE EVENT', onTap: widget.onAddEvent),
                  ]),
                  const SizedBox(height: 2),
                  Text(dateLabel, style: F.mono(size: 9, color: C.muted)),
                  const SizedBox(height: 14),

                  // ── Calendar ──────────────────────────────
                  TableCalendar(
                    firstDay: DateTime.utc(2020, 1, 1),
                    lastDay: DateTime.utc(2030, 12, 31),
                    focusedDay: _focusedDay,
                    calendarFormat: _calendarFormat,
                    startingDayOfWeek: StartingDayOfWeek.monday,
                    selectedDayPredicate: (day) {
                      return isSameDay(_selectedDay, day);
                    },
                    onDaySelected: (selectedDay, focusedDay) {
                      if (!isSameDay(_selectedDay, selectedDay)) {
                        setState(() {
                          _selectedDay = selectedDay;
                          _focusedDay = focusedDay;
                        });
                      }
                    },
                    onFormatChanged: (format) {
                      if (_calendarFormat != format) {
                        setState(() {
                          _calendarFormat = format;
                        });
                      }
                    },
                    onPageChanged: (focusedDay) {
                      _focusedDay = focusedDay;
                    },
                    calendarStyle: CalendarStyle(
                      defaultTextStyle: F.mono(size: 13, color: C.text),
                      weekendTextStyle: F.mono(size: 13, color: C.dim),
                      selectedDecoration: const BoxDecoration(color: C.orange, shape: BoxShape.circle),
                      selectedTextStyle: F.mono(size: 13, weight: FontWeight.w700, color: Colors.white),
                      todayDecoration: BoxDecoration(color: C.orange.withOpacity(0.3), shape: BoxShape.circle),
                      todayTextStyle: F.mono(size: 13, color: C.text),
                      outsideTextStyle: F.mono(size: 13, color: C.dim),
                    ),
                    daysOfWeekStyle: DaysOfWeekStyle(
                      weekdayStyle: F.raj(size: 10, weight: FontWeight.w700, color: C.muted),
                      weekendStyle: F.raj(size: 10, weight: FontWeight.w700, color: C.dim),
                    ),
                    headerStyle: HeaderStyle(
                      titleTextStyle: F.orb(size: 15, color: C.orange),
                      formatButtonTextStyle: F.raj(size: 10, weight: FontWeight.w700, color: Colors.white),
                      formatButtonDecoration: BoxDecoration(color: C.raised, borderRadius: BorderRadius.circular(12)),
                      leftChevronIcon: const Icon(Icons.chevron_left, color: C.orange),
                      rightChevronIcon: const Icon(Icons.chevron_right, color: C.orange),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // ── Expense summary bar (shown when expenses exist) ──
                  if (todayExpenses.isNotEmpty) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: C.raised,
                        borderRadius: BorderRadius.circular(8),
                        border: Border(left: BorderSide(color: C.amber, width: 3)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(children: [
                            const Text('🏁', style: TextStyle(fontSize: 14)),
                            const SizedBox(width: 8),
                            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('Today\'s Expenses',
                                  style: F.raj(size: 11, weight: FontWeight.w700, color: C.text)),
                              Text('$expenseDone / ${todayExpenses.length} logged',
                                  style: F.mono(size: 9, color: C.muted)),
                            ]),
                          ]),
                          Text('₹${expenseTotal.toStringAsFixed(0)}',
                              style: F.mono(size: 14, weight: FontWeight.w700, color: C.amber)),
                        ],
                      ),
                    ),
                  ],

                  // ── Filter chips ────────────────────────
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: ['ALL', 'TASK', 'STUDY', 'EXAM', 'HABIT', 'REMINDER', 'MEETING', 'EXPENSE']
                          .map((f) {
                        final isActive = _filter == f;
                        return GestureDetector(
                          onTap: () => setState(() => _filter = f),
                          child: Container(
                            margin: const EdgeInsets.only(right: 5),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: isActive ? (f == 'EXPENSE' ? C.amber : C.orange) : C.raised,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(f == 'EXPENSE' ? '🏁 EXPENSE' : f,
                                style: F.raj(size: 9, weight: FontWeight.w700,
                                    color: isActive ? Colors.white : C.muted)),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // ── Selected day's events ──────────────────────
                  const LTPLabel("Selected Day's Sectors"),
                  if (filtered.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(20),
                      alignment: Alignment.center,
                      child: Text(
                        _filter == 'ALL'
                            ? 'No events for this day.\nTap + FILE EVENT to add one.'
                            : 'No $_filter events this day.',
                        textAlign: TextAlign.center,
                        style: F.raj(size: 12, color: C.muted),
                      ),
                    )
                  else
                    ...filtered.map((doc) => _EventCard(doc: doc)),

                  // ── Upcoming events ─────────────────────
                  if (upcomingDocs.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    const LTPLabel('Upcoming Sectors'),
                    ...upcomingDocs.map((doc) => _EventCard(doc: doc, dimmed: true)),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _EventCard extends StatelessWidget {
  final QueryDocumentSnapshot doc;
  final bool dimmed;
  const _EventCard({required this.doc, this.dimmed = false});

  static const _priorityColors = {
    'HIGH': C.orange, 'MED': C.muted, 'LOW': C.dim, 'CRITICAL': C.red,
  };

  @override
  Widget build(BuildContext context) {
    final e = doc.data() as Map<String, dynamic>;
    final colorVal    = e['color'] as int?;
    final color       = colorVal != null ? Color(colorVal) : C.orange;
    final priority    = e['priority'] as String? ?? 'MED';
    final priorityColor = _priorityColors[priority] ?? C.muted;
    final isDone      = e['done'] as bool? ?? false;
    final isExpense   = (e['type'] as String?) == 'EXPENSE';
    final amount      = (e['amount'] as num?)?.toDouble();

    return Dismissible(
      key: Key(doc.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: C.red.withOpacity(0.15),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text('DELETE', style: F.raj(size: 10, weight: FontWeight.w700, color: C.red)),
      ),
      onDismissed: (_) => FirebaseService.deleteEvent(doc.id),
      child: GestureDetector(
        onTap: () {
          // Toggle done — for expenses this means "logged / paid"
          FirebaseService.events.doc(doc.id).update({'done': !isDone});
        },
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: dimmed ? C.raised.withOpacity(0.5) : C.raised,
            borderRadius: BorderRadius.circular(8),
            border: Border(left: BorderSide(
              color: isDone ? C.dim : color,
              width: 3,
            )),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // For expenses: show checkered flag when done, money bag when pending
            Text(
              isExpense
                  ? (isDone ? '🏁' : (e['emoji'] as String? ?? '💸'))
                  : (e['emoji'] as String? ?? '📋'),
              style: TextStyle(fontSize: 20, color: isDone ? Colors.grey : null),
            ),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Expanded(child: Text(
                  e['title'] as String? ?? '',
                  style: F.raj(size: 12, weight: FontWeight.w700,
                      color: isDone ? C.dim : C.text),
                  overflow: TextOverflow.ellipsis,
                )),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  // Show amount for expense events
                  if (isExpense && amount != null) ...[
                    Text('₹${amount.toStringAsFixed(0)}',
                        style: F.mono(size: 11, weight: FontWeight.w700,
                            color: isDone ? C.dim : C.amber)),
                    const SizedBox(width: 6),
                  ],
                  if (!isExpense) Container(
                    margin: const EdgeInsets.only(left: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      border: Border.all(color: isDone ? C.dim : priorityColor),
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: Text(priority,
                        style: F.raj(size: 8, weight: FontWeight.w700,
                            color: isDone ? C.dim : priorityColor)),
                  ),
                  if (isDone) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                      decoration: BoxDecoration(
                        color: isExpense
                            ? const Color(0x1AFFC107)  // amber tint for logged expense
                            : const Color(0x1A00E676),
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: Text(
                        isExpense ? '🏁 LOGGED' : '✓ DONE',
                        style: F.raj(size: 8, weight: FontWeight.w700,
                            color: isExpense ? C.amber : C.green),
                      ),
                    ),
                  ],
                ]),
              ]),
              const SizedBox(height: 3),
              Text(e['time'] as String? ?? '',
                  style: F.mono(size: 8, color: C.muted)),
              // Show category for expenses
              if (isExpense && (e['category'] as String? ?? '').isNotEmpty) ...[
                const SizedBox(height: 2),
                Text('Category: ${e['category']}',
                    style: F.raj(size: 9, color: C.muted)),
              ],
              if ((e['notes'] as String? ?? '').isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(e['notes'] as String,
                    style: F.raj(size: 10, color: C.dim),
                    overflow: TextOverflow.ellipsis),
              ],
            ])),
          ]),
        ),
      ),
    );
  }
}
