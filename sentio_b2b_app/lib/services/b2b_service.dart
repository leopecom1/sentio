import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Estado de una persona dentro de una empresa: su empresa, sus permisos,
/// su estado del día, sus turnos y sus datos de reloj. Habla con la base por
/// funciones (RPC) que aplican las reglas de privacidad del lado del servidor.
class B2BService extends ChangeNotifier {
  B2BService(this._s);

  final SupabaseClient _s;

  Map<String, dynamic>? company;   // b2b_my_company(): empresa, ficha, área, turno, permisos
  Map<String, dynamic>? status;    // b2b_my_status(): check-in de hoy, último puntaje, tendencia
  List<Map<String, dynamic>> appointments = [];
  List<Map<String, dynamic>> wearableWeek = [];
  bool loading = false;
  bool companyLoaded = false;   // true cuando ya sabemos si pertenece a una empresa
  String? error;

  bool get hasCompany => company != null;

  Map<String, dynamic> get membership => (company?['membership'] as Map<String, dynamic>?) ?? {};
  Map<String, dynamic> get companyInfo => (company?['company'] as Map<String, dynamic>?) ?? {};
  String get companyName => (companyInfo['brand_name'] as String?)?.isNotEmpty == true
      ? companyInfo['brand_name'] as String
      : (companyInfo['name'] as String? ?? 'tu empresa');
  String? get areaName => (company?['area'] as Map<String, dynamic>?)?['name'] as String?;
  String? get shiftName => (company?['shift'] as Map<String, dynamic>?)?['name'] as String?;

  bool consentGranted(String type) {
    final list = (company?['consents'] as List?) ?? const [];
    return list.any((e) => (e as Map)['type'].toString() == type && e['granted'] == true);
  }

  Future<void> loadCompany() async {
    if (_s.auth.currentUser == null) {
      company = null;
      companyLoaded = false;
      error = null;
      notifyListeners();
      return;
    }
    try {
      final r = await _s.rpc('b2b_my_company');
      company = (r as Map<String, dynamic>?)?.cast<String, dynamic>();
      error = null;
    } catch (e) {
      error = e.toString();
    }
    companyLoaded = true;
    notifyListeners();
  }

  Future<void> loadStatus() async {
    try {
      final r = await _s.rpc('b2b_my_status');
      status = (r as Map<String, dynamic>?)?.cast<String, dynamic>();
    } catch (e) {
      error = e.toString();
    }
    notifyListeners();
  }

  Future<void> loadAppointments() async {
    try {
      final r = await _s.rpc('b2b_my_appointments');
      appointments = ((r as List?) ?? const []).cast<Map<String, dynamic>>();
    } catch (e) {
      error = e.toString();
    }
    notifyListeners();
  }

  Future<void> loadWearableWeek() async {
    if (_s.auth.currentUser == null) return;
    final uid = _s.auth.currentUser!.id;
    try {
      final r = await _s
          .from('b2b_wearable_samples')
          .select('day, source, sleep_minutes, hrv_ms, resting_hr, steps')
          .eq('user_id', uid)
          .gte('day', DateTime.now().subtract(const Duration(days: 6)).toIso8601String().substring(0, 10))
          .order('day', ascending: false);
      wearableWeek = ((r as List?) ?? const []).cast<Map<String, dynamic>>();
    } catch (e) {
      error = e.toString();
    }
    notifyListeners();
  }

  Future<void> refreshAll() async {
    loading = true;
    notifyListeners();
    await Future.wait([loadCompany(), loadStatus(), loadAppointments(), loadWearableWeek()]);
    loading = false;
    notifyListeners();
  }

  /// Unirse a la empresa con el código de invitación y dejar asentados los permisos elegidos.
  Future<void> join({required String code, required String name, required Map<String, bool> consents}) async {
    await _s.rpc('b2b_join_company', params: {'p_code': code, 'p_display_name': name});
    for (final e in consents.entries) {
      if (e.value) {
        await _s.rpc('b2b_set_consent', params: {'p_type': e.key, 'p_granted': true});
      }
    }
    await refreshAll();
  }

  Future<void> setConsent(String type, bool granted) async {
    await _s.rpc('b2b_set_consent', params: {'p_type': type, 'p_granted': granted});
    await loadCompany();
  }

  Future<void> requestAppointment(String slots) async {
    await _s.rpc('b2b_request_appointment', params: {'p_kind': 'individual', 'p_slots': slots});
    await loadAppointments();
  }

  Future<void> cancelAppointment(String id) async {
    await _s.rpc('b2b_set_appointment', params: {'p_id': id, 'p_state': 'cancelled'});
    await loadAppointments();
  }

  Future<void> upsertWearable({
    required DateTime day,
    int? sleepMinutes,
    int? hrvMs,
    int? restingHr,
    int? steps,
    String source = 'manual',
  }) async {
    final uid = _s.auth.currentUser!.id;
    await _s.from('b2b_wearable_samples').upsert({
      'user_id': uid,
      'source': source,
      'day': day.toIso8601String().substring(0, 10),
      'sleep_minutes': sleepMinutes,
      'hrv_ms': hrvMs,
      'resting_hr': restingHr,
      'steps': steps,
      'updated_at': DateTime.now().toIso8601String(),
    }, onConflict: 'user_id, day, source');
    await loadWearableWeek();
  }

  Future<void> leave() async {
    await _s.rpc('b2b_leave_company');
    company = null;
    status = null;
    appointments = [];
    notifyListeners();
  }
}
