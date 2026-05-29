import 'package:flutter/material.dart';

class ShimmerLoading extends StatefulWidget {
  final double width;
  final double height;
  final double borderRadius;

  const ShimmerLoading({
    super.key,
    this.width = double.infinity,
    this.height = 16,
    this.borderRadius = 8,
  });

  @override
  State<ShimmerLoading> createState() => _ShimmerLoadingState();
}

class _ShimmerLoadingState extends State<ShimmerLoading>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final surfaceHigh = Theme.of(context).colorScheme.surfaceContainerHighest;
    final surfaceLow = Theme.of(context).colorScheme.surfaceContainerLow;
    return AnimatedBuilder(
      animation: _controller,
      builder: (ctx, _) {
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.borderRadius),
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [
                surfaceHigh,
                surfaceLow,
                surfaceHigh,
              ],
              stops: <double>[
                _controller.value - 0.3,
                _controller.value,
                _controller.value + 0.3,
              ].map((s) => s.clamp(0, 1).toDouble()).toList(),
            ),
          ),
        );
      },
    );
  }
}

class ShimmerReportCard extends StatelessWidget {
  const ShimmerReportCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            const ShimmerLoading(width: 64, height: 64, borderRadius: 12),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const ShimmerLoading(width: 120, height: 14),
                  const SizedBox(height: 8),
                  const ShimmerLoading(height: 12),
                  const SizedBox(height: 6),
                  Row(
                    children: const [
                      ShimmerLoading(width: 60, height: 12),
                      Spacer(),
                      ShimmerLoading(width: 40, height: 12),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
