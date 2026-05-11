import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../theme.dart';
import '../widgets/primitives.dart';
import '../services/firebase_service.dart';

class PhasePlannerScreen extends StatefulWidget {
  const PhasePlannerScreen({super.key});

  @override
  State<PhasePlannerScreen> createState() => _PhasePlannerScreenState();
}

class _PhasePlannerScreenState extends State<PhasePlannerScreen> {
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  Future<void> _sync() async {
    setState(() => _isLoading = true);
    await FirebaseService.syncGoogleTasks();
    if (mounted) setState(() => _isLoading = false);
  }

  List<QueryDocumentSnapshot> _getPhaseTasks(List<QueryDocumentSnapshot> allDocs) {
    final now = DateTime.now();
    final isPhase1 = now.day <= 15;
    
    return allDocs.where((doc) {
      final data = doc.data() as Map<String, dynamic>;
      if (data['type'] != 'TASK') return false;
      
      final dateStr = data['date'] as String?;
      if (dateStr == null) return false;
      
      try {
        final parts = dateStr.split('-');
        final year = int.parse(parts[0]);
        final month = int.parse(parts[1]);
        final day = int.parse(parts[2]);
        
        if (year == now.year && month == now.month) {
          if (isPhase1 && day <= 15) return true;
          if (!isPhase1 && day > 15) return true;
        }
      } catch (_) {}
      return false;
    }).toList();
  }

  void _showSetCostDialog(String docId, String title) {
    final ctrl = TextEditingController();
    showDialog(context: context, builder: (ctx) => AlertDialog(
      backgroundColor: C.surface,
      title: Text('Set Cost', style: F.orb(size: 14, color: C.orange)),
      content: TextField(
        controller: ctrl,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        style: F.mono(size: 16, color: C.text),
        decoration: InputDecoration(
          prefixText: '₹ ',
          prefixStyle: F.mono(size: 16, color: C.muted),
          hintText: 'Enter cost for $title',
          hintStyle: F.raj(size: 12, color: C.dim),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text('CANCEL', style: F.raj(color: C.muted))),
        TextButton(
          onPressed: () {
            final cost = double.tryParse(ctrl.text);
            if (cost != null) {
              FirebaseService.events.doc(docId).update({'cost': cost});
            }
            Navigator.pop(ctx);
          },
          child: Text('SAVE', style: F.raj(weight: FontWeight.w700, color: C.orange)),
        ),
      ],
    ));
  }

  Future<void> _markPurchased(String docId, Map<String, dynamic> data) async {
    final cost = (data['cost'] as num?)?.toDouble() ?? 0;
    if (cost <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please set a cost first!'), backgroundColor: C.amber),
      );
      return;
    }

    final isDone = data['done'] as bool? ?? false;
    if (isDone) return;

    // Log the transaction
    await FirebaseService.logTransaction({
      'amount': cost,
      'description': data['title'],
      'category': 'Planned',
      'emoji': data['emoji'] ?? '📋',
      'date': FirebaseService.todayKey,
    });

    // Mark as done
    await FirebaseService.events.doc(docId).update({'done': true});
    
    // Attempt to mark the actual Google Task as complete
    final gtaskId = data['gtaskId'] as String?;
    if (gtaskId != null) {
      await FirebaseService.completeGoogleTask(gtaskId);
    }
    
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Purchased logged: ₹$cost'), backgroundColor: C.green),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final isPhase1 = now.day <= 15;
    final phaseTitle = '${['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'][now.month-1]} Phase ${isPhase1 ? '1' : '2'}';

    return Scaffold(
      backgroundColor: C.surface,
      appBar: AppBar(
        backgroundColor: C.surface,
        elevation: 0,
        title: Text('BUDGET PLANNER', style: F.orb(size: 16, color: C.orange)),
        actions: [
          if (_isLoading)
            const Padding(padding: EdgeInsets.all(16), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: C.orange)))
          else
            IconButton(icon: const Icon(Icons.sync, color: C.orange), onPressed: _sync),
        ],
      ),
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseService.profileStream,
        builder: (context, profileSnap) {
          final profile = (profileSnap.data?.data() as Map<String, dynamic>?)?['profile'] as Map<String, dynamic>? ?? {};
          final monthlyBudget = (profile['monthlyBudget'] as num?)?.toDouble() ?? 3000;
          final phase1Budget = (profile['phase1Budget'] as num?)?.toDouble() ?? (monthlyBudget / 2);
          final phase2Budget = (profile['phase2Budget'] as num?)?.toDouble() ?? (monthlyBudget / 2);
          final phaseBudget = isPhase1 ? phase1Budget : phase2Budget;

          return StreamBuilder<QuerySnapshot>(
            stream: FirebaseService.upcomingEvents,
            builder: (context, snap) {
              final allDocs = snap.data?.docs ?? [];
              final phaseTasks = _getPhaseTasks(allDocs);
              
              double phaseEstimatedCost = 0;
              double phaseSpent = 0;
              int completedCount = 0;
              
              for (final doc in phaseTasks) {
                final data = doc.data() as Map<String, dynamic>;
                final cost = (data['cost'] as num?)?.toDouble() ?? 0;
                final isDone = data['done'] as bool? ?? false;
                
                phaseEstimatedCost += cost;
                if (isDone) {
                  phaseSpent += cost;
                  completedCount++;
                }
              }
              
              final left = phaseBudget - phaseEstimatedCost;

              return SafeArea(
                child: Column(
                  children: [
                    // Header Summary
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: const BoxDecoration(
                        border: Border(bottom: BorderSide(color: C.border)),
                      ),
                      child: Column(
                        children: [
                          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                            Text('$phaseTitle Expenses', style: F.raj(size: 16, weight: FontWeight.w700, color: C.text)),
                            Text('Left: ₹${left.toStringAsFixed(0)}', 
                              style: F.mono(size: 14, weight: FontWeight.w700, color: left < 0 ? C.red : C.green)),
                          ]),
                          const SizedBox(height: 8),
                          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                            Text('Estimated Total: ₹${phaseEstimatedCost.toStringAsFixed(0)}', style: F.mono(size: 12, color: C.muted)),
                            Text('Spent: ₹${phaseSpent.toStringAsFixed(0)}', style: F.mono(size: 12, color: C.orange)),
                          ]),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: phaseBudget > 0 ? (phaseEstimatedCost / phaseBudget).clamp(0.0, 1.0) : 0,
                              minHeight: 6,
                              backgroundColor: C.raised,
                              valueColor: AlwaysStoppedAnimation<Color>(left < 0 ? C.red : C.orange),
                            ),
                          ),
                        ],
                      ),
                    ),
                    
                    // Task List
                    Expanded(
                      child: phaseTasks.isEmpty
                          ? Center(child: Text('No Google Tasks found for this phase.\nAdd tasks to your calendar to start planning.', textAlign: TextAlign.center, style: F.raj(color: C.dim)))
                          : ListView.builder(
                              padding: const EdgeInsets.all(16),
                              itemCount: phaseTasks.length,
                              itemBuilder: (context, index) {
                                final doc = phaseTasks[index];
                                final data = doc.data() as Map<String, dynamic>;
                                final title = data['title'] as String? ?? 'Task';
                                final cost = (data['cost'] as num?)?.toDouble();
                                final isDone = data['done'] as bool? ?? false;
                                final date = data['date'] as String? ?? '';

                                return Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  decoration: BoxDecoration(
                                    color: isDone ? C.raised.withOpacity(0.5) : C.raised,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: isDone ? C.border : C.dim),
                                  ),
                                  child: ListTile(
                                    leading: GestureDetector(
                                      onTap: () => _markPurchased(doc.id, data),
                                      child: Container(
                                        width: 24, height: 24,
                                        decoration: BoxDecoration(
                                          border: Border.all(color: isDone ? C.green : C.muted),
                                          borderRadius: BorderRadius.circular(4),
                                          color: isDone ? C.green.withOpacity(0.2) : Colors.transparent,
                                        ),
                                        child: isDone ? const Icon(Icons.check, size: 16, color: C.green) : null,
                                      ),
                                    ),
                                      title: Text(
                                      title,
                                      style: F.raj(
                                        size: 14,
                                        weight: FontWeight.w600,
                                        color: isDone ? C.dim : C.text,
                                      ).copyWith(decoration: isDone ? TextDecoration.lineThrough : null),
                                    ),
                                    subtitle: Text(date, style: F.mono(size: 10, color: C.dim)),
                                    trailing: cost == null
                                        ? TextButton(
                                            onPressed: () => _showSetCostDialog(doc.id, title),
                                            child: Text('ADD COST', style: F.raj(size: 10, weight: FontWeight.w700, color: C.orange)),
                                          )
                                        : GestureDetector(
                                            onTap: isDone ? null : () => _showSetCostDialog(doc.id, title),
                                            child: Text('₹${cost.toStringAsFixed(0)}', style: F.mono(size: 14, weight: FontWeight.w700, color: isDone ? C.dim : C.amber)),
                                          ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
