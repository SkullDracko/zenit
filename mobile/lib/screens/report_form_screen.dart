import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../services/api_service.dart';
import '../services/location_service.dart';
import '../main.dart';
import 'report_detail_screen.dart';

class ReportFormScreen extends StatefulWidget {
  final double? initialLat;
  final double? initialLon;
  final double? currentLat;
  final double? currentLon;

  const ReportFormScreen({
    super.key,
    this.initialLat,
    this.initialLon,
    this.currentLat,
    this.currentLon,
  });

  @override
  State<ReportFormScreen> createState() => _ReportFormScreenState();
}

class _ReportFormScreenState extends State<ReportFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _apiService = ApiService();
  final _locationService = LocationService();
  final _picker = ImagePicker();

  String _selectedCategory = 'bache';
  double? _lat;
  double? _lon;
  XFile? _imageFile;
  Uint8List? _imageBytes;
  bool _isSubmitting = false;
  double _trafficFlow = 0.5;
  String? _locationName;
  bool _geocoding = false;

  static const _categories = [
    {'id': 'bache', 'label': 'Bache', 'icon': Icons.circle_outlined, 'color': Color(0xFFd62828)},
    {'id': 'luminaria', 'label': 'Luminaria', 'icon': Icons.light_outlined, 'color': Color(0xFFf77f00)},
    {'id': 'banqueta', 'label': 'Banqueta', 'icon': Icons.stairs_outlined, 'color': Color(0xFFe85d04)},
    {'id': 'senal', 'label': 'Señal', 'icon': Icons.signpost_outlined, 'color': Color(0xFFe63946)},
    {'id': 'basura', 'label': 'Basura', 'icon': Icons.delete_outlined, 'color': Color(0xFF6c757d)},
    {'id': 'arbol', 'label': 'Árbol', 'icon': Icons.park_outlined, 'color': Color(0xFF2d6a4f)},
    {'id': 'agua', 'label': 'Agua', 'icon': Icons.water_drop_outlined, 'color': Color(0xFF0077b6)},
    {'id': 'drenaje', 'label': 'Drenaje', 'icon': Icons.plumbing_outlined, 'color': Color(0xFF5c4d7d)},
    {'id': 'grafiti', 'label': 'Grafiti', 'icon': Icons.brush_outlined, 'color': Color(0xFF9c89b8)},
    {'id': 'otro', 'label': 'Otro', 'icon': Icons.more_horiz, 'color': Color(0xFF495057)},
  ];

  @override
  void initState() {
    super.initState();
    _lat = widget.initialLat ?? widget.currentLat;
    _lon = widget.initialLon ?? widget.currentLon;
    if (_lat != null && _lon != null) {
      _reverseGeocode();
    } else {
      _getCurrentLocation();
    }
  }

  Future<void> _reverseGeocode() async {
    if (_lat == null || _lon == null) return;
    setState(() => _geocoding = true);
    final address = await _apiService.reverseGeocode(_lat!, _lon!);
    if (mounted) setState(() { _locationName = address; _geocoding = false; });
  }

  Future<void> _getCurrentLocation() async {
    final pos = await _locationService.getCurrentLocation();
    if (mounted && pos != null) {
      setState(() { _lat = pos.latitude; _lon = pos.longitude; });
      await _reverseGeocode();
    }
  }

  bool _classifying = false;

  Future<void> _pickImage(ImageSource source) async {
    final picked = await _picker.pickImage(source: source, maxWidth: 1024);
    if (picked != null) {
      final bytes = await picked.readAsBytes();
      setState(() { _imageFile = picked; _imageBytes = bytes; });
      _autoClassify(bytes, picked.name);
    }
  }

  Future<void> _autoClassify(Uint8List imageBytes, String filename) async {
    setState(() => _classifying = true);
    try {
      final result = await _apiService.classifyImage(imageBytes, filename);
      if (mounted) {
        if (result != null) {
          final category = result['category'] as String?;
          final confidence = (result['confidence'] as num?)?.toDouble() ?? 0;
          final error = result['error'] as String?;

          if (category != null && confidence > 0.15) {
            setState(() => _selectedCategory = category);
            _showSnack('IA detectó: $category (${(confidence * 100).round()}%)');
          } else if (error != null && error.contains('not available')) {
            _showSnack('Selecciona la categoría manualmente');
          } else {
            _showSnack('Selecciona la categoría manualmente');
          }
        } else {
          _showSnack('Selecciona la categoría manualmente');
        }
      }
    } catch (e) {
      if (mounted) _showSnack('Selecciona la categoría manualmente');
    } finally {
      if (mounted) setState(() => _classifying = false);
    }
  }

  void _showImageSourceDialog() {
    final s = context;
    showModalBottomSheet(
      context: s,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                      color: s.onSurface.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 20),
              Text('Agregar foto',
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: s.onSurface)),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _imageSourceButton(s, Icons.camera_alt, 'Cámara', () {
                    Navigator.pop(ctx);
                    _pickImage(ImageSource.camera);
                  }),
                  _imageSourceButton(s, Icons.photo_library, 'Galería', () {
                    Navigator.pop(ctx);
                    _pickImage(ImageSource.gallery);
                  }),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _imageSourceButton(
      BuildContext ctx, IconData icon, String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 120,
        padding: const EdgeInsets.symmetric(vertical: 20),
        decoration: BoxDecoration(
          color: ctx.primary.withOpacity(0.08),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Icon(icon, size: 34, color: ctx.primary),
            const SizedBox(height: 8),
            Text(label,
                style: TextStyle(
                    fontWeight: FontWeight.w600, color: ctx.onSurface)),
          ],
        ),
      ),
    );
  }

  Future<void> _submitReport() async {
    if (_imageBytes == null) {
      _showSnack('Debes tomar una foto');
      return;
    }
    if (_lat == null || _lon == null) {
      _showSnack('No se pudo obtener la ubicación');
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final result = await _apiService.createReport(
        imageBytes: _imageBytes!,
        filename: _imageFile?.name ?? 'photo.jpg',
        category: _selectedCategory,
        lat: _lat!,
        lon: _lon!,
        trafficFlow: _trafficFlow,
      );

      if (mounted) {
        if (result != null) {
          _showSuccessDialog(result);
        } else {
          _showSnack('Error al enviar el reporte');
        }
      }
    } on DuplicateReportException catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        _showDuplicateDialog(e);
      }
    } catch (e) {
      if (mounted) _showSnack('Error: $e');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showSnack(String msg) {
    final s = context;
    ScaffoldMessenger.of(s).showSnackBar(SnackBar(
      content: Text(msg),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      backgroundColor: s.primary,
    ));
  }

  void _showDuplicateDialog(DuplicateReportException e) {
    final s = context;
    showDialog(
      context: s,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Text('Reporte duplicado',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: s.onSurface)),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Ya existe un reporte similar a menos de 100m.',
                style: TextStyle(color: s.onSurface.withOpacity(0.7))),
            const SizedBox(height: 12),
            ...e.duplicates.take(3).map((d) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Icon(Icons.location_on, size: 16, color: s.primary),
                      const SizedBox(width: 6),
                      Text('A ${d['distance']}m · ${d['created_at'].toString().substring(0, 10)}',
                          style: TextStyle(fontSize: 13, color: s.onSurface)),
                    ],
                  ),
                )),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('CANCELAR'),
          ),
          if (e.duplicates.isNotEmpty)
            TextButton(
              onPressed: () async {
                Navigator.pop(ctx);
                final dupId = e.duplicates[0]['id'] as String;
                final report = await _apiService.getReport(dupId);
                if (report != null && s.mounted) {
                  Navigator.push(
                    s,
                    MaterialPageRoute(
                      builder: (_) => ReportDetailScreen(report: report),
                    ),
                  );
                }
              },
              child: Text('VER REPORTE',
                  style: TextStyle(fontWeight: FontWeight.w700, color: s.primary)),
            ),
        ],
      ),
    );
  }

  void _showSuccessDialog(Map<String, dynamic> result) {
    final s = context;
    final priority = result['priority_score'] ?? 50;
    final predicted = result['predicted_category'] ?? _selectedCategory;
    final severity = result['severity_label'] ?? 'media';
    final severityIcon =
        severity == 'alta' ? '🔴' : severity == 'media' ? '🟡' : '🟢';

    showDialog(
      context: s,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.green.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check_circle,
                  color: Colors.green, size: 56),
            ),
            const SizedBox(height: 16),
            Text('Reporte enviado',
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: s.onSurface)),
            const SizedBox(height: 20),
            _resultRow(s, 'Tipo', predicted),
            _resultRow(s, 'Prioridad', '${(priority as num).round()}/100'),
            _resultRow(s, 'Severidad', '$severityIcon $severity'),
            const SizedBox(height: 20),
            Text('Gracias por ayudar a mejorar tu ciudad',
                textAlign: TextAlign.center,
                style: TextStyle(color: s.onSurface.withOpacity(0.5))),
          ],
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.pop(s, true);
              },
              child: const Text('VOLVER AL MAPA',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _resultRow(BuildContext ctx, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(color: ctx.onSurface.withOpacity(0.5))),
          Text(value,
              style: TextStyle(
                  fontWeight: FontWeight.w600, color: ctx.onSurface)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context;
    return Scaffold(
      appBar: AppBar(title: const Text('Nuevo reporte')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Tipo de falla',
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: c.onSurface)),
            const SizedBox(height: 12),
            SizedBox(
              height: 88,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _categories.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (ctx, i) {
                  final cat = _categories[i];
                  final isSelected = _selectedCategory == cat['id'];
                  return GestureDetector(
                    onTap: () =>
                        setState(() => _selectedCategory = cat['id'] as String),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 70,
                      decoration: BoxDecoration(
                        color: isSelected
                            ? (cat['color'] as Color).withOpacity(0.12)
                            : c.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isSelected
                              ? cat['color'] as Color
                              : Colors.transparent,
                          width: 2,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(cat['icon'] as IconData,
                              color: isSelected
                                  ? cat['color'] as Color
                                  : Colors.grey,
                              size: 26),
                          const SizedBox(height: 4),
                          Text(
                            cat['label'] as String,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.normal,
                              color: isSelected
                                  ? cat['color'] as Color
                                  : c.onSurface.withOpacity(0.6),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 24),

            Text('Foto',
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: c.onSurface)),
            const SizedBox(height: 8),
            GestureDetector(
              onTap: _showImageSourceDialog,
              child: Container(
                height: 200,
                decoration: BoxDecoration(
                  color: c.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: c.surfaceContainerHighest),
                ),
                child: _imageBytes != null
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.memory(_imageBytes!, fit: BoxFit.cover),
                            if (_classifying)
                              Container(
                                color: Colors.black54,
                                child: const Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      CircularProgressIndicator(color: Colors.white),
                                      SizedBox(height: 8),
                                      Text('Detectando categoría...',
                                          style: TextStyle(color: Colors.white, fontSize: 12)),
                                    ],
                                  ),
                                ),
                              ),
                            Positioned(
                              top: 8,
                              right: 8,
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: Colors.black.withOpacity(0.5),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.edit,
                                    color: Colors.white, size: 16),
                              ),
                            ),
                          ],
                        ),
                      )
                    : Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.camera_alt_outlined,
                                size: 44, color: c.onSurface.withOpacity(0.4)),
                            const SizedBox(height: 8),
                            Text('Toca para agregar foto',
                                style:
                                    TextStyle(color: c.onSurface.withOpacity(0.5))),
                          ],
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 24),

            Text('Ubicación',
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: c.onSurface)),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: c.primary.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Icons.location_on,
                          color: c.primary, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _geocoding
                          ? Text('Obteniendo dirección...',
                              style: TextStyle(
                                  color: c.onSurface.withOpacity(0.5)))
                          : _locationName != null
                              ? Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Dirección',
                                        style: TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 13,
                                            color: c.onSurface)),
                                    const SizedBox(height: 2),
                                    Text(_locationName!,
                                        style: TextStyle(
                                            color: c.onSurface.withOpacity(0.6),
                                            fontSize: 13)),
                                  ],
                                )
                              : Text('Ubicación seleccionada',
                                  style: TextStyle(
                                      color: c.onSurface.withOpacity(0.5))),
                    ),
                    IconButton(
                      icon: Icon(Icons.my_location, color: c.primary),
                      onPressed: _getCurrentLocation,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            Text('Flujo vehicular',
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: c.onSurface)),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Column(
                  children: [
                    Slider(
                      value: _trafficFlow,
                      onChanged: (v) => setState(() => _trafficFlow = v),
                      min: 0,
                      max: 1,
                      divisions: 4,
                      activeColor: c.primary,
                      inactiveColor: c.primary.withOpacity(0.15),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: ['Bajo', 'Medio-bajo', 'Medio', 'Medio-alto', 'Alto']
                          .map((l) => Text(l,
                              style: TextStyle(
                                  fontSize: 10,
                                  color: c.onSurface.withOpacity(0.5),
                                  fontWeight: FontWeight.w500)))
                          .toList(),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 32),

            SizedBox(
              height: 54,
              child: ElevatedButton.icon(
                onPressed: _isSubmitting ? null : _submitReport,
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.send_rounded, size: 20),
                label: Text(_isSubmitting ? 'Enviando...' : 'ENVIAR REPORTE',
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1)),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}
