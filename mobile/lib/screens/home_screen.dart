import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../main.dart';
import '../widgets/zenit_logo.dart';
import 'main_nav_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  final _api = ApiService();
  Map<String, dynamic>? _stats;
  bool _loading = true;

  late AnimationController _animController;
  late Animation<double> _logoAnim;
  late Animation<double> _contentAnim;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _logoAnim = CurvedAnimation(
      parent: _animController,
      curve: const Interval(0, 0.4, curve: Curves.easeOutBack),
    );
    _contentAnim = CurvedAnimation(
      parent: _animController,
      curve: const Interval(0.3, 1, curve: Curves.easeOut),
    );
    _animController.forward();
    _loadStats();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  Future<void> _loadStats() async {
    final stats = await _api.getStats();
    if (mounted) setState(() { _stats = stats; _loading = false; });
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return Scaffold(
      body: Container(
        height: size.height,
        color: deepTeal,
        child: SafeArea(
          child: Column(
            children: [
              const Spacer(flex: 1),
              FadeTransition(
                opacity: _logoAnim,
                child: ScaleTransition(
                  scale: _logoAnim,
                  child: Container(
                    width: 130,
                    height: 130,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.08),
                      shape: BoxShape.circle,
                    ),
                    child: const ZenitLogo(size: 80, color: Colors.white),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              FadeTransition(
                opacity: _contentAnim,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.15),
                    end: Offset.zero,
                  ).animate(_contentAnim),
                  child: Column(
                    children: [
                      const Text('ZENIT',
                          style: TextStyle(
                              fontSize: 34,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: 6)),
                      const SizedBox(height: 6),
                      Text('REPORTES CIUDADANOS',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w400,
                              color: Colors.white.withOpacity(0.6),
                              letterSpacing: 3)),
                      const SizedBox(height: 2),
                      Text('MEJORANDO TU CIUDAD',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w400,
                              color: Colors.white.withOpacity(0.6),
                              letterSpacing: 3)),
                    ],
                  ),
                ),
              ),
              const Spacer(flex: 1),

              FadeTransition(
                opacity: _contentAnim,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.2),
                    end: Offset.zero,
                  ).animate(_contentAnim),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: _loading
                        ? const SizedBox(height: 88)
                        : Row(
                            children: [
                              _statCard(
                                  '${_stats?['total_reports'] ?? 0}', 'REPORTES'),
                              const SizedBox(width: 12),
                              _statCard(
                                  '${_stats?['total_votes'] ?? 0}', 'VOTOS'),
                              const SizedBox(width: 12),
                              _statCard(
                                  '${_stats?['urgent_reports'] ?? 0}', 'URGENTES'),
                            ],
                          ),
                  ),
                ),
              ),
              const Spacer(flex: 1),

              FadeTransition(
                opacity: _contentAnim,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.25),
                    end: Offset.zero,
                  ).animate(_contentAnim),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 36),
                    child: Column(
                      children: [
                        _featureLine(Icons.camera_alt_outlined,
                            'Toma una foto de la falla'),
                        const SizedBox(height: 14),
                        _featureLine(Icons.map_outlined,
                            'Señala la ubicación en el mapa'),
                        const SizedBox(height: 14),
                        _featureLine(Icons.auto_awesome_outlined,
                            'IA clasifica y prioriza automáticamente'),
                      ],
                    ),
                  ),
                ),
              ),
              const Spacer(flex: 1),

              FadeTransition(
                opacity: _contentAnim,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.3),
                    end: Offset.zero,
                  ).animate(_contentAnim),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: ElevatedButton.icon(
                        onPressed: () => Navigator.push(
                          context,
                          PageRouteBuilder(
                            pageBuilder: (_, __, ___) => const MainNavScreen(),
                            transitionsBuilder: (_, animation, __, child) =>
                                SlideTransition(
                              position: Tween<Offset>(
                                begin: const Offset(0, 0.12),
                                end: Offset.zero,
                              ).animate(CurvedAnimation(
                                  parent: animation, curve: Curves.easeOut)),
                              child: FadeTransition(
                                  opacity: animation, child: child),
                            ),
                            transitionDuration:
                                const Duration(milliseconds: 400),
                          ),
                        ),
                        icon: const Icon(Icons.map_rounded, size: 20),
                        label: const Text('IR AL MAPA',
                            style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.5)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: deepTeal,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statCard(String value, String label) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withOpacity(0.1)),
        ),
        child: Column(
          children: [
            Text(value,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(label,
                style: TextStyle(
                    color: Colors.white.withOpacity(0.55),
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 1)),
          ],
        ),
      ),
    );
  }

  Widget _featureLine(IconData icon, String text) {
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.08),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: Colors.white, size: 18),
        ),
        const SizedBox(width: 14),
        Text(text,
            style: TextStyle(
                fontSize: 14,
                color: Colors.white.withOpacity(0.75),
                fontWeight: FontWeight.w400)),
      ],
    );
  }
}
