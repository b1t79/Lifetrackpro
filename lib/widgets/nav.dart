import 'package:flutter/material.dart';
import '../theme.dart';

const _tabs = [
  {'id': 'pitwall', 'label': 'PITWALL',    'icon': '⬡'},
  {'id': 'tel',     'label': 'TELEMETRY',  'icon': '◎'},
  {'id': 'fuel',    'label': 'FUEL LOAD',  'icon': '◈'},
  {'id': 'flight',  'label': 'FLT PLAN',   'icon': '◫'},
  {'id': 'budget',  'label': 'OPS BUDGET', 'icon': '◰'},
];

class BottomNav extends StatelessWidget {
  final String active;
  final void Function(String) onTab;

  const BottomNav({super.key, required this.active, required this.onTab});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.transparent,
      ),
      child: Row(
        children: _tabs.map((t) {
          final isActive = active == t['id'];
          return Expanded(
            child: GestureDetector(
              onTap: () => onTab(t['id']!),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                color: Colors.transparent,
                border: Border(
                    top: BorderSide(
                      color: isActive ? C.orange : Colors.transparent,
                      width: 2,
                    ),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      t['icon']!,
                      style: TextStyle(fontSize: 13, color: isActive ? C.orange : C.dim),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      t['label']!,
                      style: F.raj(size: 6.5, weight: FontWeight.w700,
                          color: isActive ? C.orange : C.dim),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class SectorStrip extends StatelessWidget {
  final String activeTab;
  const SectorStrip({super.key, required this.activeTab});

  @override
  Widget build(BuildContext context) {
    final segs = [
      {'label': 'FUEL LOAD',  'val': '1,240 / 2,000 kcal', 'tab': 'fuel'},
      {'label': 'TELEMETRY',  'val': '6,248 / 10,000',      'tab': 'tel'},
      {'label': 'OPS BUDGET', 'val': '₹1,435 / ₹3,000',    'tab': 'budget'},
    ];
    return Container(
      decoration: BoxDecoration(
        color: C.surface,
        border: Border(top: BorderSide(color: C.border)),
      ),
      child: Row(
        children: segs.asMap().entries.map((e) {
          final i = e.key;
          final s = e.value;
          final isActive = s['tab'] == activeTab;
          return Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                border: Border(
                  right: i < 2 ? BorderSide(color: C.border) : BorderSide.none,
                  top: BorderSide(
                    color: isActive ? C.orange : Colors.transparent,
                    width: 2,
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(s['label']!,
                      style: F.raj(size: 7, weight: FontWeight.w700,
                          color: isActive ? C.orange : C.muted)),
                  const SizedBox(height: 2),
                  Text(s['val']!,
                      style: F.mono(size: 9, color: isActive ? C.text : C.dim),
                      overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
