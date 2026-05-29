import 'package:flutter/material.dart';
import '../models/report.dart';

class ReportMarkerWidget extends StatelessWidget {
  final Report report;
  final VoidCallback onTap;

  const ReportMarkerWidget({
    super.key,
    required this.report,
    required this.onTap,
  });

  Color _priorityColor(double? score) {
    if (score == null) return Colors.grey;
    if (score >= 70) return const Color(0xFFd62828);
    if (score >= 40) return const Color(0xFFf77f00);
    return const Color(0xFF2d6a4f);
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'pendiente': return Colors.orange;
      case 'en_proceso': return Colors.blue;
      case 'resuelto': return Colors.green;
      default: return Colors.grey;
    }
  }

  IconData _getIcon(String category) {
    switch (category.toLowerCase()) {
      case 'bache': return Icons.circle_outlined;
      case 'luminaria': return Icons.light_outlined;
      case 'banqueta': return Icons.stairs_outlined;
      case 'senal': return Icons.signpost_outlined;
      case 'basura': return Icons.delete_outlined;
      case 'arbol': return Icons.park_outlined;
      case 'agua': return Icons.water_drop_outlined;
      case 'drenaje': return Icons.plumbing_outlined;
      case 'grafiti': return Icons.brush_outlined;
      default: return Icons.report_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pColor = _priorityColor(report.priorityScore);
    final sColor = _statusColor(report.status);
    final icon = _getIcon(report.predictedCategory ?? report.category);

    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: pColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: [
                BoxShadow(
                  color: pColor.withOpacity(0.35),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsets.only(right: 4),
                  decoration: BoxDecoration(
                    color: sColor,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1),
                  ),
                ),
                Icon(icon, color: Colors.white, size: 12),
                const SizedBox(width: 4),
                Text(
                  '${report.voteCount}',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: pColor,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2.5),
              boxShadow: [
                BoxShadow(color: pColor.withOpacity(0.3), blurRadius: 4),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
