import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import '../config/supabase_config.dart';

class ApartmentLocationSetup extends StatefulWidget {
  final String apartmentId;
  final Map<String, dynamic>? existingData;
  final VoidCallback onSaved;

  const ApartmentLocationSetup({
    super.key,
    required this.apartmentId,
    this.existingData,
    required this.onSaved,
  });

  @override
  State<ApartmentLocationSetup> createState() => _ApartmentLocationSetupState();
}

class _ApartmentLocationSetupState extends State<ApartmentLocationSetup> {
  GoogleMapController? _mapController;
  LatLng _pinPosition = const LatLng(12.9716, 77.5946); // default Bangalore
  bool _locating = true;
  bool _saving = false;
  String _fullAddress = '';
  String _city = '';
  String _state = '';
  bool _geocoding = false;
  Timer? _geocodeDebounce;

  @override
  void initState() {
    super.initState();
    // If existing location, start there
    final lat = widget.existingData?['latitude'] as double?;
    final lng = widget.existingData?['longitude'] as double?;
    if (lat != null && lng != null) {
      _pinPosition = LatLng(lat, lng);
      _fullAddress = widget.existingData?['full_address'] as String? ?? '';
      _city = widget.existingData?['city'] as String? ?? '';
      _state = widget.existingData?['state'] as String? ?? '';
      _locating = false;
    } else {
      _goToCurrentLocation();
    }
  }

  @override
  void dispose() {
    _geocodeDebounce?.cancel();
    _mapController?.dispose();
    super.dispose();
  }

  Future<void> _goToCurrentLocation() async {
    setState(() => _locating = true);
    try {
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.deniedForever) {
        if (mounted) setState(() => _locating = false);
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high);
      final latLng = LatLng(pos.latitude, pos.longitude);
      if (mounted) {
        setState(() { _pinPosition = latLng; _locating = false; });
        _mapController?.animateCamera(CameraUpdate.newLatLngZoom(latLng, 17));
        _reverseGeocode(latLng);
      }
    } catch (_) {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _onCameraMove(CameraPosition pos) {
    _pinPosition = pos.target;
    _geocodeDebounce?.cancel();
    _geocodeDebounce = Timer(const Duration(milliseconds: 600), () {
      _reverseGeocode(_pinPosition);
    });
  }

  Future<void> _reverseGeocode(LatLng pos) async {
    if (mounted) setState(() => _geocoding = true);
    try {
      final url =
          'https://nominatim.openstreetmap.org/reverse?lat=${pos.latitude}&lon=${pos.longitude}&format=json&addressdetails=1';
      final res = await http.get(Uri.parse(url),
          headers: {'User-Agent': 'WynkWashCommunity/1.0'});
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final addr = data['address'] as Map<String, dynamic>? ?? {};
        final city = (addr['city'] ??
                addr['city_district'] ??
                addr['town'] ??
                addr['state_district'] ??
                addr['village'] ??
                addr['county'] ??
                '')
            .toString()
            .trim();
        final state = (addr['state'] ?? '').toString().trim();
        final road = (addr['road'] ?? addr['suburb'] ?? addr['neighbourhood'] ?? '').toString();
        final postcode = (addr['postcode'] ?? '').toString();
        final full = [road, city, state, postcode].where((s) => s.isNotEmpty).join(', ');
        if (mounted) {
          setState(() {
            _city = city;
            _state = state;
            _fullAddress = full;
            _geocoding = false;
          });
        }
      }
    } catch (_) {
      if (mounted) setState(() => _geocoding = false);
    }
  }

  Future<void> _confirm() async {
    setState(() => _saving = true);
    try {
      final res = await http.patch(
        Uri.parse(
            '${SupabaseConfig.url}/rest/v1/apartments?id=eq.${widget.apartmentId}'),
        headers: {
          'Content-Type': 'application/json',
          'apikey': SupabaseConfig.anonKey,
          'Authorization': 'Bearer ${SupabaseConfig.anonKey}',
          'Prefer': 'return=minimal',
        },
        body: jsonEncode({
          'latitude': _pinPosition.latitude,
          'longitude': _pinPosition.longitude,
          'full_address': _fullAddress,
          'city': _city.isNotEmpty ? _city : null,
          'state': _state.isNotEmpty ? _state : null,
          'location_set': true,
        }),
      );
      print('[LocationSetup] PATCH status=${res.statusCode} body=${res.body}');
      if (res.statusCode == 200 || res.statusCode == 204) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Location saved successfully')),
          );
          widget.onSaved();
          Navigator.pop(context);
        }
      } else {
        throw Exception('Failed to save (${res.statusCode}): ${res.body}');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.redAccent),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // Google Map
          GoogleMap(
            initialCameraPosition: CameraPosition(target: _pinPosition, zoom: 16),
            onMapCreated: (c) {
              _mapController = c;
              if (!_locating) {
                _reverseGeocode(_pinPosition);
              }
            },
            onCameraMove: _onCameraMove,
            onTap: (latLng) {
              setState(() {
                _pinPosition = latLng;
              });
              _mapController?.animateCamera(CameraUpdate.newLatLng(latLng));
              _reverseGeocode(latLng);
            },
            markers: {
              Marker(
                markerId: const MarkerId('custom_apartment_pin'),
                position: _pinPosition,
                draggable: true,
                onDragEnd: (newPosition) {
                  setState(() {
                    _pinPosition = newPosition;
                  });
                  _mapController?.animateCamera(CameraUpdate.newLatLng(newPosition));
                  _reverseGeocode(newPosition);
                },
                icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
              ),
            },
            myLocationEnabled: true,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
            mapToolbarEnabled: false,
          ),

          // Top bar
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  _mapBtn(Icons.arrow_back, () => Navigator.maybePop(context)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [BoxShadow(color: Colors.black.withAlpha(25), blurRadius: 8)],
                      ),
                      child: const Text('Drop pin on your apartment',
                          style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF01102B))),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // My location FAB
          Positioned(
            right: 16,
            bottom: 230,
            child: FloatingActionButton.small(
              heroTag: 'my_loc',
              backgroundColor: Colors.white,
              onPressed: _goToCurrentLocation,
              child: const Icon(Icons.my_location, color: Color(0xFF01102B)),
            ),
          ),

          // Bottom sheet
          Positioned(
            left: 0, right: 0, bottom: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 36),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 20)],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40, height: 4,
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                          color: Colors.grey[300], borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
                  const Text('Set Apartment Location',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF01102B))),
                  const SizedBox(height: 4),
                  const Text('Tap the map or drag the pin to place it precisely on your apartment building.',
                      style: TextStyle(fontSize: 13, color: Colors.grey)),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF01102B).withAlpha(13),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.location_on_outlined, color: Color(0xFF01102B), size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _geocoding
                              ? const Text('Detecting address...',
                                  style: TextStyle(color: Colors.grey, fontSize: 13))
                              : Text(
                                  _fullAddress.isNotEmpty ? _fullAddress : 'Move the pin to detect address',
                                  style: const TextStyle(
                                      fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF01102B)),
                                ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: (_saving || _geocoding || _locating) ? null : _confirm,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF01102B),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      child: _saving
                          ? const SizedBox(height: 20, width: 20,
                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                          : const Text('Confirm Location',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Loading overlay
          if (_locating)
            Container(
              color: Colors.black38,
              child: const Center(child: CircularProgressIndicator(color: Colors.white)),
            ),
        ],
      ),
    );
  }

  Widget _mapBtn(IconData icon, VoidCallback onTap) => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [BoxShadow(color: Colors.black.withAlpha(25), blurRadius: 8)],
        ),
        child: IconButton(icon: Icon(icon, color: const Color(0xFF01102B)), onPressed: onTap),
      );
}
