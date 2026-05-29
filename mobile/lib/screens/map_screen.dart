import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import '../models/report.dart';
import '../services/api_service.dart';
import '../services/location_service.dart';
import '../widgets/report_marker.dart';
import '../main.dart';
import 'report_form_screen.dart';
import 'report_detail_screen.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final MapController _mapController = MapController();
  final ApiService _apiService = ApiService();
  final LocationService _locationService = LocationService();
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();

  List<Report> _reports = [];
  Position? _currentPosition;
  bool _isLoading = true;
  String? _filterCategory;
  double? _filterMinPriority;

  List<Map<String, dynamic>> _searchResults = [];
  bool _isSearching = false;
  bool _showResults = false;
  Timer? _debounce;

  static const LatLng _defaultCenter = LatLng(19.4326, -99.1332);

  @override
  void initState() {
    super.initState();
    _initLocation();
    _loadReports();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _initLocation() async {
    final pos = await _locationService.getCurrentLocation();
    if (mounted) {
      setState(() {
        _currentPosition = pos;
        _isLoading = false;
      });
      if (pos != null) {
        _mapController.move(LatLng(pos.latitude, pos.longitude), 15.0);
      }
    }
  }

  Future<void> _loadReports() async {
    final reports = await _apiService.getReports();
    if (mounted) setState(() => _reports = reports);
  }

  List<Report> get _filteredReports {
    return _reports.where((r) {
      if (r.status == 'resuelto') return false;
      if (_filterCategory != null) {
        final cat = r.predictedCategory ?? r.category;
        if (cat != _filterCategory) return false;
      }
      if (_filterMinPriority != null) {
        if ((r.priorityScore ?? 0) < _filterMinPriority!) return false;
      }
      return true;
    }).toList();
  }

  void _onSearchChanged(String query) {
    _debounce?.cancel();
    if (query.trim().isEmpty) {
      setState(() {
        _searchResults = [];
        _showResults = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 500), () => _fetchSuggestions(query));
  }

  Future<void> _fetchSuggestions(String query) async {
    if (query.trim().isEmpty) return;
    if (!mounted) return;
    setState(() => _isSearching = true);
    try {
      final uri = Uri.parse(
          'https://photon.komoot.io/api/?q=${Uri.encodeComponent(query)}&limit=20&bbox=-118.4,14.5,-86.7,32.8');
      final response = await http.get(uri, headers: {
        'User-Agent': 'zenit_app/2.0',
      });
      if (mounted) {
        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          final List features = data['features'] ?? [];
          final results = features.where((f) {
            final props = f['properties'] ?? {};
            final countrycode = props['countrycode'] ?? '';
            return countrycode == 'MX';
          }).map<Map<String, dynamic>>((f) {
            final props = f['properties'] ?? {};
            final coords = f['geometry']?['coordinates'] ?? [0, 0];
            final name = props['name'] ?? '';
            final street = props['street'] ?? '';
            final housenumber = props['housenumber'] ?? '';
            final city = props['city'] ?? props['district'] ?? props['locality'] ?? '';
            final state = props['state'] ?? '';
            final parts = <String>[];
            if (name.isNotEmpty) parts.add(name);
            if (street.isNotEmpty && street != name) parts.add(street);
            if (housenumber.isNotEmpty) parts.add(housenumber);
            if (city.isNotEmpty) parts.add(city);
            final displayName = parts.join(', ');
            return {
              'lat': coords[1].toString(),
              'lon': coords[0].toString(),
              'display_name': displayName,
              'type': props['osm_value'] ?? props['type'] ?? '',
              'name': name,
              'street': street,
              'housenumber': housenumber,
              'city': city,
            };
          }).toList();
          setState(() {
            _searchResults = results;
            _showResults = _searchResults.isNotEmpty;
            _isSearching = false;
          });
        } else {
          setState(() => _isSearching = false);
        }
      }
    } catch (_) {
      if (mounted) setState(() => _isSearching = false);
    }
  }

  void _selectSearchResult(Map<String, dynamic> result) {
    final lat = double.parse(result['lat']);
    final lon = double.parse(result['lon']);
    final displayName = result['display_name'] ?? '';
    _mapController.move(LatLng(lat, lon), 16.0);
    _searchController.text = displayName;
    _searchController.selection = TextSelection.fromPosition(
      TextPosition(offset: _searchController.text.length),
    );
    setState(() {
      _searchResults = [];
      _showResults = false;
    });
    _showLocationActionSheet(lat, lon, displayName);
  }

  void _showLocationActionSheet(double lat, double lon, String displayName) {
    final c = context;
    showModalBottomSheet(
      context: c,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final s = ctx;
        return Container(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36, height: 4,
                decoration: BoxDecoration(
                  color: s.onSurface.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: s.primary.withOpacity(0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.location_on, color: s.primary, size: 24),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          displayName.split(',')[0],
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: s.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          displayName.split(',').skip(1).join(',').trim(),
                          style: TextStyle(
                            fontSize: 12,
                            color: s.onSurface.withOpacity(0.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _navigateToReportForm(lat: lat, lon: lon);
                  },
                  icon: const Icon(Icons.add_location_alt, size: 18),
                  label: const Text('REPORTAR AQUÍ',
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1)),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.explore, size: 18),
                  label: const Text('SOLO IR A LA UBICACIÓN',
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  IconData _typeToIcon(String type) {
    switch (type) {
      case 'house':
      case 'building':
      case 'commercial':
      case 'retail':
      case 'industrial':
        return Icons.business;
      case 'residential':
      case 'apartments':
        return Icons.home;
      case 'road':
      case 'street':
      case 'primary':
      case 'secondary':
      case 'tertiary':
      case 'residential':
      case 'pedestrian':
        return Icons.signpost;
      case 'city':
      case 'town':
      case 'village':
      case 'municipality':
      case 'neighbourhood':
      case 'suburb':
        return Icons.location_city;
      case 'state':
      case 'province':
        return Icons.map;
      case 'country':
        return Icons.public;
      case 'postcode':
        return Icons.markunread_mailbox;
      case 'river':
      case 'stream':
      case 'lake':
      case 'water':
        return Icons.water;
      case 'park':
      case 'forest':
      case 'nature_reserve':
      case 'garden':
        return Icons.park;
      case 'hospital':
      case 'clinic':
      case 'pharmacy':
        return Icons.local_hospital;
      case 'school':
      case 'university':
      case 'college':
        return Icons.school;
      case 'restaurant':
      case 'cafe':
      case 'bar':
      case 'fast_food':
        return Icons.restaurant;
      case 'hotel':
      case 'hostel':
      case 'motel':
        return Icons.hotel;
      case 'bank':
      case 'atm':
        return Icons.account_balance;
      case 'fuel':
        return Icons.local_gas_station;
      case 'parking':
        return Icons.local_parking;
      case 'place_of_worship':
      case 'church':
      case 'mosque':
        return Icons.church;
      case 'museum':
      case 'theatre':
      case 'cinema':
        return Icons.museum;
      case 'station':
      case 'bus_station':
      case 'train_station':
        return Icons.directions_bus;
      default:
        return Icons.place;
    }
  }

  String _typeLabel(String type) {
    switch (type) {
      case 'house':
      case 'building':
      case 'commercial':
      case 'retail':
      case 'industrial':
        return 'EDIFICIO';
      case 'residential':
      case 'apartments':
        return 'CASA';
      case 'road':
      case 'street':
      case 'primary':
      case 'secondary':
      case 'tertiary':
      case 'residential':
      case 'pedestrian':
        return 'CALLE';
      case 'city':
      case 'town':
      case 'village':
      case 'municipality':
      case 'neighbourhood':
      case 'suburb':
        return 'CIUDAD';
      case 'state':
      case 'province':
        return 'ESTADO';
      case 'country':
        return 'PAÍS';
      case 'postcode':
        return 'CP';
      case 'river':
      case 'stream':
      case 'lake':
      case 'water':
        return 'AGUA';
      case 'park':
      case 'forest':
      case 'nature_reserve':
      case 'garden':
        return 'PARQUE';
      case 'hospital':
      case 'clinic':
      case 'pharmacy':
        return 'HOSPITAL';
      case 'school':
      case 'university':
      case 'college':
        return 'ESCUELA';
      case 'restaurant':
      case 'cafe':
      case 'bar':
      case 'fast_food':
        return 'RESTAURANTE';
      case 'hotel':
      case 'hostel':
      case 'motel':
        return 'HOTEL';
      case 'bank':
      case 'atm':
        return 'BANCO';
      case 'fuel':
        return 'GASOLINERA';
      case 'parking':
        return 'ESTACIONAMIENTO';
      case 'place_of_worship':
      case 'church':
      case 'mosque':
        return 'IGLESIA';
      case 'museum':
      case 'theatre':
      case 'cinema':
        return 'MUSEO';
      case 'station':
      case 'bus_station':
      case 'train_station':
        return 'TRANSPORTE';
      default:
        return 'LUGAR';
    }
  }

  void _navigateToReportForm({double? lat, double? lon}) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReportFormScreen(
          initialLat: lat,
          initialLon: lon,
          currentLat: _currentPosition?.latitude,
          currentLon: _currentPosition?.longitude,
        ),
      ),
    );
    if (result == true) _loadReports();
  }

  void _showFilterSheet() {
    final c = context;
    showModalBottomSheet(
      context: c,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final s = ctx;
        return StatefulBuilder(
          builder: (ctx, setSheetState) => Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                        color: s.onSurface.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(2))),
                const SizedBox(height: 20),
                Text('Filtrar reportes',
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: s.onSurface)),
                const SizedBox(height: 20),
                Text('Categoría',
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: s.onSurface)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: const Text('Todas'),
                      selected: _filterCategory == null,
                      onSelected: (_) {
                        setState(() => _filterCategory = null);
                        Navigator.pop(ctx);
                      },
                      selectedColor: s.primary,
                      labelStyle: TextStyle(
                          color: _filterCategory == null
                              ? s.onPrimary
                              : s.onSurface),
                    ),
                    ...['bache', 'luminaria', 'banqueta', 'basura'].map((cat) =>
                        ChoiceChip(
                          label: Text(cat[0].toUpperCase() + cat.substring(1)),
                          selected: _filterCategory == cat,
                          onSelected: (_) {
                            setState(() => _filterCategory = cat);
                            Navigator.pop(ctx);
                          },
                          selectedColor: s.primary,
                          labelStyle: TextStyle(
                              color: _filterCategory == cat
                                  ? s.onPrimary
                                  : s.onSurface),
                        )),
                  ],
                ),
                const SizedBox(height: 16),
                Text('Prioridad',
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: s.onSurface)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: [
                    ChoiceChip(
                      label: const Text('Todas'),
                      selected: _filterMinPriority == null,
                      onSelected: (_) {
                        setState(() => _filterMinPriority = null);
                        Navigator.pop(ctx);
                      },
                      selectedColor: s.primary,
                      labelStyle: TextStyle(
                          color: _filterMinPriority == null
                              ? s.onPrimary
                              : s.onSurface),
                    ),
                    ChoiceChip(
                      label: const Text('≥ 70 Urgente'),
                      selected: _filterMinPriority == 70,
                      onSelected: (_) {
                        setState(() => _filterMinPriority = 70);
                        Navigator.pop(ctx);
                      },
                      selectedColor: Colors.red,
                      labelStyle: TextStyle(
                          color: _filterMinPriority == 70
                              ? s.onPrimary
                              : s.onSurface),
                    ),
                    ChoiceChip(
                      label: const Text('≥ 40 Media'),
                      selected: _filterMinPriority == 40,
                      onSelected: (_) {
                        setState(() => _filterMinPriority = 40);
                        Navigator.pop(ctx);
                      },
                      selectedColor: Colors.orange,
                      labelStyle: TextStyle(
                          color: _filterMinPriority == 40
                              ? s.onPrimary
                              : s.onSurface),
                    ),
                  ],
                ),
                if (_filterCategory != null || _filterMinPriority != null) ...[
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: () {
                        setState(() {
                          _filterCategory = null;
                          _filterMinPriority = null;
                        });
                        Navigator.pop(ctx);
                      },
                      child: const Text('LIMPIAR FILTROS'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _searchLocation(String query) async {
    if (query.trim().isEmpty) return;
    if (!mounted) return;
    if (_searchResults.isNotEmpty) {
      _selectSearchResult(_searchResults[0]);
      return;
    }
    setState(() => _isSearching = true);
    try {
      final uri = Uri.parse(
          'https://photon.komoot.io/api/?q=${Uri.encodeComponent(query)}&limit=20&bbox=-118.4,14.5,-86.7,32.8');
      final response = await http.get(uri, headers: {
        'User-Agent': 'zenit_app/2.0',
      });
      if (!mounted) return;
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final List features = data['features'] ?? [];
        final results = features.where((f) {
          final props = f['properties'] ?? {};
          final countrycode = props['countrycode'] ?? '';
          return countrycode == 'MX';
        }).map<Map<String, dynamic>>((f) {
          final props = f['properties'] ?? {};
          final coords = f['geometry']?['coordinates'] ?? [0, 0];
          final name = props['name'] ?? '';
          final street = props['street'] ?? '';
          final housenumber = props['housenumber'] ?? '';
          final city = props['city'] ?? props['district'] ?? props['locality'] ?? '';
          final state = props['state'] ?? '';
          final parts = <String>[];
          if (name.isNotEmpty) parts.add(name);
          if (street.isNotEmpty && street != name) parts.add(street);
          if (housenumber.isNotEmpty) parts.add(housenumber);
          if (city.isNotEmpty) parts.add(city);
          final displayName = parts.join(', ');
          return {
            'lat': coords[1].toString(),
            'lon': coords[0].toString(),
            'display_name': displayName,
            'type': props['osm_value'] ?? props['type'] ?? '',
            'name': name,
            'street': street,
            'housenumber': housenumber,
            'city': city,
          };
        }).toList();
        if (results.isNotEmpty) {
          setState(() {
            _searchResults = results;
            _showResults = true;
            _isSearching = false;
          });
        } else {
          setState(() => _isSearching = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No se encontraron resultados en México')),
          );
        }
      } else {
        setState(() => _isSearching = false);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isSearching = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Error al buscar la dirección')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredReports;
    final c = context;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: c.primary,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text('Z',
                  style: TextStyle(
                      color: c.onPrimary,
                      fontWeight: FontWeight.w900,
                      fontSize: 14)),
            ),
            const SizedBox(width: 10),
            const Text('ZENIT',
                style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                    letterSpacing: 2)),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.filter_list_rounded,
                color: _filterCategory != null || _filterMinPriority != null
                    ? c.primary
                    : c.onSurface),
            onPressed: _showFilterSheet,
          ),
          Container(
            margin: const EdgeInsets.only(right: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: filtered.isNotEmpty
                  ? c.primary.withOpacity(0.1)
                  : Colors.grey.withOpacity(0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.report, size: 16, color: c.primary),
                const SizedBox(width: 4),
                Text('${filtered.length}',
                    style: TextStyle(
                        fontWeight: FontWeight.w600, color: c.primary)),
              ],
            ),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Stack(
              children: [
                RefreshIndicator(
                  onRefresh: _loadReports,
                  child: FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: _currentPosition != null
                          ? LatLng(_currentPosition!.latitude,
                              _currentPosition!.longitude)
                          : _defaultCenter,
                      initialZoom: 14.0,
                      onTap: (tapPosition, point) {
                        if (_showResults) {
                          setState(() {
                            _showResults = false;
                            _searchResults = [];
                          });
                        }
                        _showAddReportDialog(point);
                      },
                    ),
                    children: [
                      TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.zenit.app',
                      ),
                      if (_currentPosition != null)
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: LatLng(_currentPosition!.latitude,
                                  _currentPosition!.longitude),
                              width: 40,
                              height: 40,
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: c.primary.withOpacity(0.15),
                                  shape: BoxShape.circle,
                                ),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: c.primary,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                        color: c.onPrimary, width: 2),
                                  ),
                                  child: Icon(Icons.my_location,
                                      color: c.onPrimary, size: 16),
                                ),
                              ),
                            ),
                          ],
                        ),
                      MarkerLayer(
                        markers: filtered.map((report) {
                          return Marker(
                            point: LatLng(report.lat, report.lon),
                            width: 80,
                            height: 80,
                            child: ReportMarkerWidget(
                              report: report,
                              onTap: () => _showReportDetail(report),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),

                // Search bar
                Positioned(
                  top: MediaQuery.of(context).padding.top + 60,
                  left: 16,
                  right: 16,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: BackdropFilter(
                          filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                          child: TextField(
                            focusNode: _searchFocusNode,
                            controller: _searchController,
                            decoration: InputDecoration(
                              hintText: 'Buscar dirección...',
                              prefixIcon: Icon(Icons.search, size: 20, color: c.primary),
                              suffixIcon: _searchController.text.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.clear, size: 18),
                                      onPressed: () {
                                        _searchController.clear();
                                        setState(() {
                                          _searchResults = [];
                                          _showResults = false;
                                        });
                                      },
                                    )
                                  : null,
                              filled: true,
                              fillColor: c.surface.withOpacity(0.9),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide.none,
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 12),
                            ),
                            onSubmitted: _searchLocation,
                            onChanged: _onSearchChanged,
                          ),
                        ),
                      ),
                      if (_showResults && _searchResults.isNotEmpty)
                        Container(
                          margin: const EdgeInsets.only(top: 4),
                          constraints: const BoxConstraints(maxHeight: 240),
                          decoration: BoxDecoration(
                            color: c.surface.withOpacity(0.95),
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.15),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                              child: ListView.builder(
                              padding: EdgeInsets.zero,
                              shrinkWrap: true,
                              itemCount: _searchResults.length,
                              itemBuilder: (ctx, i) {
                                final r = _searchResults[i];
                                final displayName = r['display_name'] ?? '';
                                final type = r['type'] ?? '';
                                final name = r['name'] ?? '';
                                final street = r['street'] ?? '';
                                final housenumber = r['housenumber'] ?? '';
                                final city = r['city'] ?? '';

                                final icon = _typeToIcon(type);
                                final typeLabel = _typeLabel(type);
                                
                                final title = name.isNotEmpty ? name : street;
                                final subtitle = [
                                  if (street.isNotEmpty && name != street) street,
                                  if (housenumber.isNotEmpty) housenumber,
                                  if (city.isNotEmpty) city,
                                ].join(', ');

                                return InkWell(
                                  onTap: () => _selectSearchResult(r),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 10),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Icon(icon,
                                            size: 18, color: c.primary),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                title.isNotEmpty ? title : displayName.split(',')[0],
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                  color: c.onSurface,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                subtitle.isNotEmpty ? subtitle : displayName.split(',').skip(1).join(',').trim(),
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  color: c.onSurface.withOpacity(0.5),
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: c.primary.withOpacity(0.1),
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            typeLabel,
                                            style: TextStyle(
                                              fontSize: 10,
                                              color: c.primary,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      if (_isSearching)
                        Container(
                          margin: const EdgeInsets.only(top: 4),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: c.surface.withOpacity(0.95),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: c.primary,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text('Buscando...',
                                  style: TextStyle(
                                      fontSize: 13, color: c.onSurface)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),

                // Empty state overlay
                if (filtered.isEmpty && !_isLoading)
                  Positioned(
                    top: MediaQuery.of(context).padding.top + 110,
                    left: 16,
                    right: 16,
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: c.surface.withOpacity(0.9),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.info_outline,
                              size: 18, color: c.primary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _filterCategory != null
                                  ? 'No hay reportes de esta categoría en el mapa'
                                  : 'No hay reportes en el mapa',
                              style: TextStyle(
                                  fontSize: 13, color: c.onSurface),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FloatingActionButton.small(
            heroTag: 'locate',
            onPressed: _initLocation,
            backgroundColor: c.surface,
            child: Icon(Icons.my_location, color: c.primary),
          ),
          const SizedBox(height: 12),
          FloatingActionButton.extended(
            heroTag: 'report',
            onPressed: () => _navigateToReportForm(
              lat: _currentPosition?.latitude,
              lon: _currentPosition?.longitude,
            ),
            backgroundColor: c.primary,
            icon: Icon(Icons.add_location_alt, color: c.onPrimary),
            label: Text('REPORTAR',
                style: TextStyle(
                    color: c.onPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    letterSpacing: 1)),
          ),
        ],
      ),
    );
  }

  void _showAddReportDialog(LatLng point) {
    final c = context;
    showModalBottomSheet(
      context: c,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final s = ctx;
        return Container(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: s.onSurface.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: s.primary.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.add_location_alt,
                    color: s.primary, size: 30),
              ),
              const SizedBox(height: 16),
              Text('Reportar aquí',
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: s.onSurface)),
              const SizedBox(height: 6),
              Text('Ubicación seleccionada en el mapa',
                  style: TextStyle(
                      color: s.onSurface.withOpacity(0.5), fontSize: 14)),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _navigateToReportForm(
                        lat: point.latitude, lon: point.longitude);
                  },
                  icon: const Icon(Icons.arrow_forward, size: 18),
                  label: const Text('CONTINUAR',
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showReportDetail(Report report) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => ReportDetailScreen(report: report)),
    );
    _loadReports();
  }
}
