import 'dart:async';
import 'dart:io' show Platform, File;
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:sentio_b2b_app/models/profile.dart';
import 'package:sentio_b2b_app/models/checkin.dart';
import 'package:sentio_b2b_app/models/journal_entry.dart';
import 'package:sentio_b2b_app/models/chat_message.dart';
import 'package:sentio_b2b_app/models/community_post.dart';
import 'package:sentio_b2b_app/models/community_comment.dart';
import 'package:sentio_b2b_app/models/community_story.dart';
import 'package:sentio_b2b_app/models/community_user.dart';
import 'package:sentio_b2b_app/models/gamification.dart';
import 'package:sentio_b2b_app/services/notification_service.dart';
import 'package:sentio_b2b_app/services/community_service.dart';
import 'package:sentio_b2b_app/services/finance_service.dart';
import 'package:sentio_b2b_app/services/notifications_service.dart';
import 'package:sentio_b2b_app/services/gamification_service.dart';
import 'package:sentio_b2b_app/models/financial_account.dart';
import 'package:sentio_b2b_app/models/financial_transaction.dart';
import 'package:sentio_b2b_app/models/custom_category.dart';
import 'package:sentio_b2b_app/models/user_goal.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum CelebrationEvent { xpGained, streakMilestone, levelUp, achievementUnlocked }

class CelebrationData {
  final CelebrationEvent event;
  final int? xpAmount;
  final int? streakCount;
  final ResilienceLevel? newLevel;
  final Achievement? achievement;

  const CelebrationData({
    required this.event,
    this.xpAmount,
    this.streakCount,
    this.newLevel,
    this.achievement,
  });
}

class AppProvider extends ChangeNotifier {
  final _supabase = Supabase.instance.client;

  Profile? _profile;
  List<Checkin> _checkins = [];
  List<JournalEntry> _journalEntries = [];
  List<ChatConversation> _conversations = [];
  List<ChatMessage> _currentMessages = [];
  String? _currentConversationId;
  bool _isLoading = false;
  bool _isAuthenticated = false;
  // Forced update: si la versión instalada es menor que el mínimo remoto,
  // la app muestra una pantalla bloqueante con botón a la tienda.
  bool _forceUpdateRequired = false;
  String? _forceUpdateStoreUrl;

  // Si está en true, las cuentas nuevas necesitan aprobación del admin antes de
  // entrar. Default false (registro abierto). Se controla desde app_config.
  bool _requireAccountApproval = false;
  // Metas del usuario (normales + diarias).
  List<UserGoal> _goals = [];
  // Config del asistente IA (cacheada por sesión, editable desde el admin).
  final Map<String, String> _aiConfig = {};
  List<Map<String, dynamic>> _aiKnowledge = [];
  bool _aiSettingsLoaded = false;
  Checkin? _todayCheckin;
  String _dailyPhrase = '';
  List<Map<String, dynamic>> _articles = [];
  List<Map<String, dynamic>> _routines = [];

  // Community
  List<CommunityPost> _communityPosts = [];
  List<CommunityStory> _communityStories = [];
  List<CommunityUser> _communityUsers = [];
  List<CommunityComment> _postComments = [];
  final Set<String> _likedPostIds = {};
  final Set<String> _followedUserIds = {};
  final Set<String> _blockedUserIds = {};

  // Finance
  List<FinancialAccount> _financialAccounts = [];
  List<FinancialTransaction> _financialTransactions = [];
  List<CustomCategory> _customCategories = [];

  // Notifications
  List<AppNotification> _notifications = [];
  int _unreadNotifications = 0;
  Timer? _notificationsPolling;

  // Gamification
  int _totalXp = 0;
  String _selectedCommunityCategory = 'Todo';
  List<Achievement> _achievements = [];

  // Celebrations queue
  final List<CelebrationData> _pendingCelebrations = [];
  Set<String> _celebratedAchievementIds = {};

  // Getters
  Profile? get profile => _profile;
  List<Checkin> get checkins => _checkins;
  List<JournalEntry> get journalEntries => _journalEntries;
  List<ChatConversation> get conversations => _conversations;
  List<ChatMessage> get currentMessages => _currentMessages;
  String? get currentConversationId => _currentConversationId;
  bool get isLoading => _isLoading;
  bool get isAuthenticated => _isAuthenticated;
  bool get forceUpdateRequired => _forceUpdateRequired;
  String? get forceUpdateStoreUrl => _forceUpdateStoreUrl;
  bool get requireAccountApproval => _requireAccountApproval;
  List<UserGoal> get goals => _goals;
  List<UserGoal> get oneTimeGoals =>
      _goals.where((g) => !g.isRecurring).toList();
  List<UserGoal> get recurringGoals =>
      _goals.where((g) => g.isRecurring).toList();
  Checkin? get todayCheckin => _todayCheckin;
  String get dailyPhrase => _dailyPhrase;
  bool get hasCompletedOnboarding => _profile?.onboardingCompleted ?? false;
  bool get isApproved => _profile?.isApproved ?? false;
  // Wizard-seen is in-memory only: resets on every cold start so the wizard
  // shows again if the user isn't logged in.
  bool _wizardSeen = false;
  bool get wizardSeen => _wizardSeen;

  Future<void> markWizardSeen({
    List<String>? pressureTypes,
    String? currentMood,
    int? energy,
    List<String>? goals,
  }) async {
    _wizardSeen = true;
    if (pressureTypes != null || currentMood != null || energy != null || goals != null) {
      final prefs = await SharedPreferences.getInstance();
      if (pressureTypes != null) await prefs.setStringList('pending_pressures', pressureTypes);
      if (currentMood != null) await prefs.setString('pending_mood', currentMood);
      if (energy != null) await prefs.setInt('pending_energy', energy);
      if (goals != null) await prefs.setStringList('pending_goals', goals);
    }
    notifyListeners();
  }

  Future<void> applyPendingOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    final pressures = prefs.getStringList('pending_pressures');
    final mood = prefs.getString('pending_mood');
    final energy = prefs.getInt('pending_energy');
    final goals = prefs.getStringList('pending_goals');
    if (pressures == null && mood == null && energy == null && goals == null) return;
    try {
      await completeOnboarding(
        pressureTypes: pressures ?? const [],
        currentMood: mood ?? 'calm',
        energy: energy ?? 5,
        goals: goals ?? const [],
      );
      await prefs.remove('pending_pressures');
      await prefs.remove('pending_mood');
      await prefs.remove('pending_energy');
      await prefs.remove('pending_goals');
    } catch (e) {
      debugPrint('applyPendingOnboarding failed: $e');
    }
  }
  String get userName => _profile?.firstName ?? 'amigo';
  List<Map<String, dynamic>> get articles => _articles;
  List<Map<String, dynamic>> get routines => _routines;
  List<CommunityPost> get communityPosts => _communityPosts;
  List<CommunityStory> get communityStories => _communityStories;
  List<CommunityUser> get communityUsers => _communityUsers;
  List<CommunityComment> get postComments => _postComments;

  // Finance getters
  List<FinancialAccount> get financialAccounts => _financialAccounts;
  List<FinancialTransaction> get financialTransactions => _financialTransactions;
  List<CustomCategory> get customCategories => _customCategories;
  List<CustomCategory> customCategoriesForType(String type) =>
      _customCategories.where((c) => c.type == type).toList();

  // Notifications getters
  List<AppNotification> get notifications => _notifications;
  int get unreadNotifications => _unreadNotifications;

  // ============ NOTIFICATIONS ============
  Future<void> loadNotifications() async {
    _notifications = await NotificationsService.instance.loadAll();
    _unreadNotifications = _notifications.where((n) => !n.isRead).length;
    notifyListeners();
  }

  Future<void> markNotificationRead(String id) async {
    await NotificationsService.instance.markAsRead(id);
    _notifications = _notifications.map((n) => n.id == id ? n.copyWith(isRead: true) : n).toList();
    _unreadNotifications = _notifications.where((n) => !n.isRead).length;
    notifyListeners();
  }

  Future<void> markAllNotificationsRead() async {
    await NotificationsService.instance.markAllAsRead();
    _notifications = _notifications.map((n) => n.copyWith(isRead: true)).toList();
    _unreadNotifications = 0;
    notifyListeners();
  }

  Future<void> deleteNotification(String id) async {
    await NotificationsService.instance.delete(id);
    _notifications = _notifications.where((n) => n.id != id).toList();
    _unreadNotifications = _notifications.where((n) => !n.isRead).length;
    notifyListeners();
  }

  // ---- Preferencias de notificaciones (por categoría) ----
  // categoría: 'all' (master) | habitos | comunidad | reactivacion | progreso
  Future<Map<String, Map<String, bool>>> loadNotificationPreferences() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return {};
    try {
      final rows = await _supabase
          .from('notification_preferences')
          .select('category, in_app, push, email')
          .eq('user_id', userId);
      final out = <String, Map<String, bool>>{};
      for (final r in (rows as List)) {
        out[r['category'] as String] = {
          'in_app': r['in_app'] as bool? ?? true,
          'push': r['push'] as bool? ?? true,
          'email': r['email'] as bool? ?? true,
        };
      }
      return out;
    } catch (_) {
      return {};
    }
  }

  Future<void> setNotificationPreference(
    String category, {
    required bool inApp,
    required bool push,
    required bool email,
  }) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;
    await _supabase.from('notification_preferences').upsert({
      'user_id': userId,
      'category': category,
      'in_app': inApp,
      'push': push,
      'email': email,
    }, onConflict: 'user_id,category');
  }

  void _startNotificationsPolling() {
    _notificationsPolling?.cancel();
    _notificationsPolling = Timer.periodic(const Duration(seconds: 30), (_) async {
      if (_supabase.auth.currentUser == null) return;
      final count = await NotificationsService.instance.unreadCount();
      if (count != _unreadNotifications) {
        await loadNotifications();
      }
    });
  }

  void _stopNotificationsPolling() {
    _notificationsPolling?.cancel();
    _notificationsPolling = null;
  }

  double get totalBalance {
    return _financialAccounts.fold(0.0, (sum, a) => sum + a.balance);
  }

  /// Balance grouped by currency: {'USD': 1234.5, 'ARS': 5000.0, ...}
  Map<String, double> get balanceByCurrency {
    final Map<String, double> result = {};
    for (final a in _financialAccounts) {
      result[a.currency] = (result[a.currency] ?? 0) + a.balance;
    }
    return result;
  }

  /// Monthly income grouped by currency
  Map<String, double> get monthlyIncomeByCurrency {
    final now = DateTime.now();
    final firstOfMonth = DateTime(now.year, now.month, 1);
    final Map<String, double> result = {};
    for (final t in _financialTransactions) {
      if (!t.isIncome || t.transactionDate.isBefore(firstOfMonth)) continue;
      final currency = _currencyForTx(t);
      result[currency] = (result[currency] ?? 0) + t.amount;
    }
    return result;
  }

  /// Monthly expenses grouped by currency
  Map<String, double> get monthlyExpensesByCurrency {
    final now = DateTime.now();
    final firstOfMonth = DateTime(now.year, now.month, 1);
    final Map<String, double> result = {};
    for (final t in _financialTransactions) {
      if (!t.isExpense || t.transactionDate.isBefore(firstOfMonth)) continue;
      final currency = _currencyForTx(t);
      result[currency] = (result[currency] ?? 0) + t.amount;
    }
    return result;
  }

  String _currencyForTx(FinancialTransaction t) {
    final acc = _financialAccounts
        .where((a) => a.id == t.accountId)
        .firstOrNull;
    return acc?.currency ?? t.currency;
  }

  double get monthlyExpenses {
    final now = DateTime.now();
    final firstOfMonth = DateTime(now.year, now.month, 1);
    return _financialTransactions
        .where((t) => t.isExpense && !t.transactionDate.isBefore(firstOfMonth))
        .fold(0.0, (sum, t) => sum + t.amount);
  }

  double get monthlyIncome {
    final now = DateTime.now();
    final firstOfMonth = DateTime(now.year, now.month, 1);
    return _financialTransactions
        .where((t) => t.isIncome && !t.transactionDate.isBefore(firstOfMonth))
        .fold(0.0, (sum, t) => sum + t.amount);
  }

  // Gamification getters
  int get totalXp => _totalXp;
  ResilienceLevel get resilienceLevel => ResilienceLevel.fromXp(_totalXp);
  List<Achievement> get achievements => _achievements;
  String get selectedCommunityCategory => _selectedCommunityCategory;
  List<CelebrationData> get pendingCelebrations => _pendingCelebrations;

  void consumeCelebration() {
    if (_pendingCelebrations.isNotEmpty) {
      _pendingCelebrations.removeAt(0);
      notifyListeners();
    }
  }

  int get focusScore {
    if (_checkins.isEmpty) return 0;
    final recent = _checkins.take(14).toList();
    if (recent.isEmpty) return 0;
    final avgEnergy = recent.map((c) => c.energyLevel).reduce((a, b) => a + b) / recent.length;
    final avgStress = recent.map((c) => c.stressLevel).reduce((a, b) => a + b) / recent.length;
    final consistency = (_profile?.checkinStreak ?? 0).clamp(0, 14) / 14.0;
    return (((avgEnergy / 5.0) * 40 + ((5 - avgStress) / 5.0) * 30 + consistency * 30) * 100 / 100).round().clamp(0, 100);
  }

  List<double> get weeklyEvolutionEmotional {
    final now = DateTime.now();
    return List.generate(7, (i) {
      final day = now.subtract(Duration(days: 6 - i));
      final dayCheckins = _checkins.where((c) =>
        c.createdAt.year == day.year && c.createdAt.month == day.month && c.createdAt.day == day.day
      ).toList();
      if (dayCheckins.isEmpty) return 0.0;
      return dayCheckins.map((c) => c.energyLevel.toDouble()).reduce((a, b) => a + b) / dayCheckins.length / 5.0;
    });
  }

  void setCommunityCategory(String category) {
    _selectedCommunityCategory = category;
    notifyListeners();
  }

  void _calculateXp() {
    final p = _profile;
    if (p == null) return;
    _totalXp = (p.totalCheckins * XpRewards.checkin) +
        (p.totalJournalEntries * XpRewards.journalEntry) +
        (p.totalToolsUsed * XpRewards.toolCompleted) +
        (p.totalChatMessages ~/ 5 * XpRewards.chatSession) +
        ((p.longestStreak ~/ 7) * XpRewards.streakBonus7);
    _updateAchievements();
  }

  void _addXp(int amount) {
    final oldLevel = ResilienceLevel.fromXp(_totalXp);
    _totalXp += amount;
    final newLevel = ResilienceLevel.fromXp(_totalXp);

    // Enqueue XP celebration
    _pendingCelebrations.add(CelebrationData(
      event: CelebrationEvent.xpGained,
      xpAmount: amount,
    ));

    // Detect level-up
    if (newLevel.level > oldLevel.level) {
      _pendingCelebrations.add(CelebrationData(
        event: CelebrationEvent.levelUp,
        newLevel: newLevel,
      ));
    }

    _updateAchievements();
    notifyListeners();
  }

  void _updateAchievements() {
    final p = _profile;
    if (p == null) return;

    final defs = Achievement.definitions;
    _achievements = defs.map((d) {
      bool unlocked = false;
      switch (d['id']) {
        case 'first_checkin': unlocked = p.totalCheckins >= 1; break;
        case 'writer_5': unlocked = p.totalJournalEntries >= 5; break;
        case 'streak_7': unlocked = p.longestStreak >= 7; break;
        case 'breather_10': unlocked = p.totalToolsUsed >= 10; break;
        case 'talker_10': unlocked = p.totalChatMessages >= 50; break;
        case 'connected': unlocked = _communityPosts.any((post) => post.userId == p.id); break;
        case 'deep_5': unlocked = _checkins.where((c) => c.isDeep).length >= 5; break;
        case 'streak_30': unlocked = p.longestStreak >= 30; break;
        case 'routine_10': unlocked = p.totalToolsUsed >= 20; break;
        case 'resilient': unlocked = resilienceLevel.level >= 5; break;
        case 'finance_first': unlocked = p.totalTransactions >= 1; break;
        case 'finance_10': unlocked = p.totalTransactions >= 10; break;
        case 'receipt_scanner': unlocked = _financialTransactions.where((t) => t.isFromScan).length >= 5; break;
        case 'finance_advisor': break; // unlocked manually when advice is requested
        default: unlocked = false;
      }
      return Achievement(
        id: d['id']!,
        name: d['name']!,
        description: d['description']!,
        iconName: d['icon']!,
        category: d['category']!,
        isUnlocked: unlocked,
      );
    }).toList();

    // Enqueue celebrations only for achievements not yet celebrated
    for (final a in _achievements) {
      if (a.isUnlocked && !_celebratedAchievementIds.contains(a.id)) {
        _pendingCelebrations.add(CelebrationData(
          event: CelebrationEvent.achievementUnlocked,
          achievement: a,
        ));
        _celebratedAchievementIds.add(a.id);
      }
    }
    // Persist celebrated achievements (scoped per user)
    final userId = _supabase.auth.currentUser?.id;
    if (userId != null) {
      SharedPreferences.getInstance().then((prefs) {
        prefs.setStringList('celebrated_achievements_$userId', _celebratedAchievementIds.toList());
      });
    }
  }

  /// Load celebrated achievements for the currently logged-in user
  Future<void> _loadCelebratedAchievements() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) {
      _celebratedAchievementIds = {};
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    _celebratedAchievementIds = (prefs.getStringList('celebrated_achievements_$userId') ?? []).toSet();

    // Migration: if the user has unlocked achievements but no celebrated record,
    // mark all currently unlocked ones as already celebrated (avoid re-triggering)
    if (_celebratedAchievementIds.isEmpty && _profile != null) {
      final defs = Achievement.definitions;
      final p = _profile!;
      final List<String> wouldUnlock = [];
      for (final d in defs) {
        bool unlocked = false;
        switch (d['id']) {
          case 'first_checkin': unlocked = p.totalCheckins >= 1; break;
          case 'writer_5': unlocked = p.totalJournalEntries >= 5; break;
          case 'streak_7': unlocked = p.longestStreak >= 7; break;
          case 'breather_10': unlocked = p.totalToolsUsed >= 10; break;
          case 'talker_10': unlocked = p.totalChatMessages >= 50; break;
          case 'connected': unlocked = _communityPosts.any((post) => post.userId == p.id); break;
          case 'deep_5': unlocked = _checkins.where((c) => c.isDeep).length >= 5; break;
          case 'streak_30': unlocked = p.longestStreak >= 30; break;
          case 'routine_10': unlocked = p.totalToolsUsed >= 20; break;
          case 'finance_first': unlocked = p.totalTransactions >= 1; break;
          case 'finance_10': unlocked = p.totalTransactions >= 10; break;
          case 'receipt_scanner': unlocked = _financialTransactions.where((t) => t.isFromScan).length >= 5; break;
        }
        if (unlocked) wouldUnlock.add(d['id']!);
      }
      // Pre-mark them so we don't re-celebrate on first login after fix
      _celebratedAchievementIds = wouldUnlock.toSet();
      await prefs.setStringList('celebrated_achievements_$userId', _celebratedAchievementIds.toList());
    }
  }

  void setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  // ============ FORCED UPDATE ============
  /// Compara dos versiones semánticas ("1.2.3"). Ignora el build (+N).
  /// Devuelve negativo si a es menor que b, 0 si son iguales, positivo si mayor.
  int _compareVersions(String a, String b) {
    List<int> parts(String v) => v
        .split('+')
        .first
        .trim()
        .split('.')
        .map((e) => int.tryParse(e.trim()) ?? 0)
        .toList();
    final pa = parts(a), pb = parts(b);
    for (var i = 0; i < 3; i++) {
      final x = i < pa.length ? pa[i] : 0;
      final y = i < pb.length ? pb[i] : 0;
      if (x != y) return x.compareTo(y);
    }
    return 0;
  }

  /// Chequea contra `app_config` si la versión instalada quedó por debajo del
  /// mínimo soportado. Fail-open: ante cualquier error (sin red, etc.) NO
  /// bloquea, para no dejar a nadie afuera por un problema transitorio.
  Future<void> _checkForceUpdate() async {
    // La app de empresas no usa las versiones mínimas de la app de consumo (app_config).
    // La actualización se gestiona por la tienda de cada programa.
    return;
    // ignore: dead_code
    try {
      final info = await PackageInfo.fromPlatform();
      final current = info.version; // ej. "1.0.0"
      final minKey = Platform.isIOS ? 'min_ios_version' : 'min_android_version';
      final urlKey = Platform.isIOS ? 'ios_store_url' : 'android_store_url';

      final rows = await _supabase
          .from('app_config')
          .select('key, value')
          .inFilter('key', [minKey, urlKey, 'require_account_approval']);

      String? minVersion;
      String? storeUrl;
      for (final r in rows as List) {
        if (r['key'] == minKey) minVersion = r['value'] as String?;
        if (r['key'] == urlKey) storeUrl = r['value'] as String?;
        if (r['key'] == 'require_account_approval') {
          _requireAccountApproval = (r['value'] as String?)?.trim() == 'true';
        }
      }

      if (minVersion != null &&
          minVersion.trim().isNotEmpty &&
          _compareVersions(current, minVersion) < 0) {
        _forceUpdateRequired = true;
        _forceUpdateStoreUrl = storeUrl;
        notifyListeners();
      }
    } catch (e) {
      // Fail-open: no bloqueamos si no se pudo verificar.
      debugPrint('Force-update check skipped: $e');
    }
  }

  // ============ INIT ============
  Future<void> initialize() async {
    // Antes que nada: ¿hay que forzar actualización?
    await _checkForceUpdate();

    // Load celebrated achievements for current user (per-user scoped)
    await _loadCelebratedAchievements();

    final session = _supabase.auth.currentSession;
    if (session != null) {
      _isAuthenticated = true;
      try {
        await _loadUserData().timeout(const Duration(seconds: 10));
      } catch (e) {
        debugPrint('User data loading timed out or failed: $e');
      }
    }

    // Load gamification config from server
    await GamificationService.instance.loadConfig();

    // Load community data from Supabase
    await loadCommunityData();

    // Listen for auth state changes
    _supabase.auth.onAuthStateChange.listen((data) async {
      final event = data.event;
      if (event == AuthChangeEvent.signedIn) {
        _isAuthenticated = true;
        await _loadUserData();
        notifyListeners();
      } else if (event == AuthChangeEvent.signedOut) {
        _clearData();
        notifyListeners();
      }
    });
  }

  Future<void> _loadUserData() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;

    await Future.wait([
      _loadProfile(userId),
      _loadCheckins(userId),
      _loadJournalEntries(userId),
      _loadConversations(userId),
      _loadDailyPhrase(),
      _loadArticles(),
      _loadRoutines(),
      _loadFinancialData(),
      loadBlockedUsers(),
      loadGoals(),
    ]);

    _findTodayCheckin();
    // Load celebrated achievements BEFORE calculating XP so we don't re-celebrate
    await _loadCelebratedAchievements();
    _calculateXp();
    // Load notifications and start polling
    await loadNotifications();
    _startNotificationsPolling();
    // Vincular push al usuario (no-op si OneSignal no está configurado)
    notifyListeners();
  }

  Future<void> refreshProfile() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;
    await _loadProfile(userId);
    notifyListeners();
  }

  Future<void> _loadProfile(String userId) async {
    try {
      final data = await _supabase
          .from('profiles')
          .select()
          .eq('id', userId)
          .single();
      _profile = Profile.fromJson(data);
    } catch (e) {
      debugPrint('Error loading profile: $e');
    }
  }

  Future<void> _loadCheckins(String userId) async {
    try {
      final data = await _supabase
          .from('checkins')
          .select()
          .eq('user_id', userId)
          .order('created_at', ascending: false)
          .limit(100);
      _checkins = (data as List).map((e) => Checkin.fromJson(e)).toList();
    } catch (e) {
      debugPrint('Error loading checkins: $e');
    }
  }

  Future<void> _loadJournalEntries(String userId) async {
    try {
      final data = await _supabase
          .from('journal_entries')
          .select()
          .eq('user_id', userId)
          .order('created_at', ascending: false)
          .limit(100);
      _journalEntries =
          (data as List).map((e) => JournalEntry.fromJson(e)).toList();
    } catch (e) {
      debugPrint('Error loading journal entries: $e');
    }
  }

  Future<void> _loadConversations(String userId) async {
    try {
      final data = await _supabase
          .from('chat_conversations')
          .select()
          .eq('user_id', userId)
          .order('created_at', ascending: false)
          .limit(50);
      _conversations =
          (data as List).map((e) => ChatConversation.fromJson(e)).toList();
    } catch (e) {
      debugPrint('Error loading conversations: $e');
    }
  }

  /// Recarga la lista de conversaciones (para el panel de historial).
  Future<void> reloadConversations() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;
    await _loadConversations(userId);
    notifyListeners();
  }

  Future<void> _loadDailyPhrase() async {
    try {
      final data = await _supabase
          .from('daily_phrases')
          .select()
          .eq('is_active', true);
      final phrases = data as List;
      if (phrases.isNotEmpty) {
        final random = phrases[Random().nextInt(phrases.length)];
        _dailyPhrase = random['phrase'] ?? '';
      }
    } catch (e) {
      // Fallback phrase
      _dailyPhrase = 'No necesitás tener todas las respuestas. Solo la siguiente.';
    }
  }

  Future<void> _loadArticles() async {
    try {
      final data = await _supabase
          .from('articles')
          .select()
          .eq('is_published', true)
          .order('sort_order');
      _articles = List<Map<String, dynamic>>.from(data);
    } catch (e) {
      debugPrint('Error loading articles: $e');
    }
  }

  Future<void> _loadRoutines() async {
    try {
      final data = await _supabase
          .from('routines')
          .select()
          .eq('is_published', true)
          .order('sort_order');
      _routines = List<Map<String, dynamic>>.from(data);
    } catch (e) {
      debugPrint('Error loading routines: $e');
    }
  }

  void _findTodayCheckin() {
    final now = DateTime.now();
    try {
      _todayCheckin = _checkins.firstWhere((c) =>
          c.createdAt.year == now.year &&
          c.createdAt.month == now.month &&
          c.createdAt.day == now.day);
    } catch (_) {
      _todayCheckin = null;
    }
  }

  void _clearData() {
    _profile = null;
    _checkins = [];
    _journalEntries = [];
    _conversations = [];
    _currentMessages = [];
    _currentConversationId = null;
    _isAuthenticated = false;
    _todayCheckin = null;
    _dailyPhrase = '';
    _articles = [];
    _routines = [];
    _financialAccounts = [];
    _financialTransactions = [];
    _notifications = [];
    _unreadNotifications = 0;
    _blockedUserIds.clear();
    _stopNotificationsPolling();
    _celebratedAchievementIds = {};
    // NOTE: do NOT delete 'celebrated_achievements_*' keys — they are per-user
    // and should survive sign-out so the user doesn't see celebrations again
    // when signing back in.
  }

  // ============ AUTH ============
  Future<void> signUp(String email, String password, String name) async {
    setLoading(true);
    try {
      final response = await _supabase.auth.signUp(
        email: email,
        password: password,
        data: {'full_name': name},
      );

      if (response.user != null) {
        _isAuthenticated = true;
        await _loadUserData();
        await applyPendingOnboarding();
      }
    } catch (e) {
      rethrow;
    } finally {
      setLoading(false);
    }
  }

  Future<void> signIn(String email, String password) async {
    setLoading(true);
    try {
      final response = await _supabase.auth.signInWithPassword(
        email: email,
        password: password,
      );

      if (response.user != null) {
        _isAuthenticated = true;
        await _loadUserData();
        await applyPendingOnboarding();
      }
    } catch (e) {
      rethrow;
    } finally {
      setLoading(false);
    }
  }

  Future<void> signOut() async {
    await _supabase.auth.signOut();
    _clearData();
    notifyListeners();
  }

  // ============ METAS ============
  Future<void> loadGoals() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;
    try {
      final data = await _supabase
          .from('user_goals')
          .select()
          .eq('user_id', userId)
          .order('is_completed')
          .order('created_at', ascending: false);
      _goals = (data as List).map((e) => UserGoal.fromJson(e)).toList();
      notifyListeners();
    } catch (e) {
      debugPrint('Error loading goals: $e');
    }
  }

  Future<void> addGoal(String title,
      {String recurrence = 'none',
      int? intervalDays,
      String source = 'manual'}) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null || title.trim().isEmpty) return;
    try {
      final data = await _supabase.from('user_goals').insert({
        'user_id': userId,
        'title': title.trim(),
        'is_daily': recurrence == 'daily',
        'recurrence': recurrence,
        'interval_days': intervalDays,
        'source': source,
      }).select().single();
      _goals.insert(0, UserGoal.fromJson(data));
      notifyListeners();
    } catch (e) {
      debugPrint('Error adding goal: $e');
      rethrow;
    }
  }

  Future<void> toggleGoal(UserGoal g) async {
    final newVal = !g.isCompleted;
    try {
      await _supabase.from('user_goals').update({
        'is_completed': newVal,
        'completed_at': newVal ? DateTime.now().toIso8601String() : null,
      }).eq('id', g.id);
      final idx = _goals.indexWhere((x) => x.id == g.id);
      if (idx != -1) {
        _goals[idx] = UserGoal(
          id: g.id,
          title: g.title,
          isDaily: g.isDaily,
          isCompleted: newVal,
          completedAt: newVal ? DateTime.now() : null,
          source: g.source,
          recurrence: g.recurrence,
          intervalDays: g.intervalDays,
          createdAt: g.createdAt,
        );
      }
      notifyListeners();
    } catch (e) {
      debugPrint('Error toggling goal: $e');
    }
  }

  Future<void> deleteGoal(String id) async {
    try {
      await _supabase.from('user_goals').delete().eq('id', id);
      _goals.removeWhere((g) => g.id == id);
      notifyListeners();
    } catch (e) {
      debugPrint('Error deleting goal: $e');
    }
  }

  /// Extrae sugerencias de meta `[META: ...]` de un mensaje del asistente.
  static final RegExp _metaRe =
      RegExp(r'\[META:\s*(.+?)\s*\]', caseSensitive: false);
  static List<String> parseGoalSuggestions(String content) => _metaRe
      .allMatches(content)
      .map((m) => m.group(1)!.trim())
      .where((s) => s.isNotEmpty)
      .toList();

  /// Quita los marcadores `[META: ...]` del texto visible.
  static String stripGoalMarkers(String content) => content
      .replaceAll(_metaRe, '')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();

  // ============ PASSWORD RESET (código de 6 dígitos por email) ============

  /// Solicita el envío de un código de 6 dígitos al email indicado.
  /// El backend (RPC `request_password_reset`) genera el código, lo guarda
  /// hasheado y lo manda por Resend. Por privacidad, siempre responde OK,
  /// exista o no el email.
  Future<void> requestPasswordReset(String email) async {
    await _supabase.rpc('request_password_reset', params: {
      'p_email': email.trim().toLowerCase(),
    });
  }

  /// Verifica el código de 6 dígitos y, si es válido, fija la nueva contraseña.
  /// En éxito, deja al usuario logueado automáticamente con la nueva clave.
  Future<void> verifyPasswordReset(
    String email,
    String code,
    String newPassword,
  ) async {
    await _supabase.rpc('verify_password_reset', params: {
      'p_email': email.trim().toLowerCase(),
      'p_code': code.trim(),
      'p_new_password': newPassword,
    });
    // La contraseña ya cambió en el backend: iniciamos sesión con ella.
    await signIn(email.trim(), newPassword);
  }

  /// Elimina permanentemente la cuenta del usuario y todos sus datos.
  /// (Requisito Apple 5.1.1(v) / Google Play). El borrado en el backend
  /// cascadea desde auth.users hacia profiles y todas las tablas.
  Future<bool> deleteAccount() async {
    try {
      await _supabase.rpc('delete_current_user');
      try {
        await _supabase.auth.signOut();
      } catch (_) {/* la sesión puede invalidarse al borrar el usuario */}
      _clearData();
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Error deleting account: $e');
      return false;
    }
  }

  // ============ ONBOARDING ============
  Future<void> completeOnboarding({
    required List<String> pressureTypes,
    required String currentMood,
    required int energy,
    required List<String> goals,
  }) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;

    try {
      await _supabase.from('profiles').upsert({
        'id': userId,
        'onboarding_completed': true,
        'pressure_types': pressureTypes,
        'current_mood': currentMood,
        'initial_energy': energy,
        'goals': goals,
        'updated_at': DateTime.now().toIso8601String(),
      });

      // Reload profile
      await _loadProfile(userId);
      notifyListeners();
    } catch (e) {
      debugPrint('Error completing onboarding: $e');
      rethrow;
    }
  }

  // ============ CHECK-IN ============
  Future<void> saveCheckin({
    required String emotion,
    required int energy,
    required int stress,
    int? mentalClarity,
    int? motivation,
    int? financialPressure,
    int? control,
    int? dayQuality,
    String? note,
    String? notePrompt,
  }) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;

    final isDeep = mentalClarity != null;
    // Umbral de alerta ampliado: estrés máximo, o estrés alto con energía muy baja.
    final isCrisis = stress == 5 || (stress >= 4 && energy <= 2);

    try {
      final data = await _supabase.from('checkins').insert({
        'user_id': userId,
        'primary_emotion': emotion,
        'energy_level': energy,
        'stress_level': stress,
        'mental_clarity': mentalClarity,
        'motivation_level': motivation,
        'financial_pressure': financialPressure,
        'control_feeling': control,
        'day_quality': dayQuality,
        'note': note,
        'note_prompt': notePrompt,
        'is_deep': isDeep,
        'is_crisis': isCrisis,
      }).select().single();

      final checkin = Checkin.fromJson(data);
      _checkins.insert(0, checkin);
      _todayCheckin = checkin;

      // Reload profile to get updated streak/counts
      await _loadProfile(userId);
      _addXp(isDeep ? XpRewards.deepCheckin : XpRewards.checkin);

      // Cancel today's streak danger notification
      NotificationService.instance.cancelTodayStreakDanger();

      // Detect streak milestones
      final streak = _profile?.checkinStreak ?? 0;
      const milestones = [7, 14, 30, 60, 100];
      if (milestones.contains(streak)) {
        _pendingCelebrations.add(CelebrationData(
          event: CelebrationEvent.streakMilestone,
          streakCount: streak,
        ));
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Error saving checkin: $e');
      rethrow;
    }
  }

  bool get hasCheckedInToday {
    if (_checkins.isEmpty) return false;
    final now = DateTime.now();
    return _checkins.any((c) =>
        c.createdAt.year == now.year &&
        c.createdAt.month == now.month &&
        c.createdAt.day == now.day);
  }

  // ============ JOURNAL ============
  Future<bool> saveJournalEntry({
    required String content,
    String? prompt,
    String? emotion,
    List<String>? tags,
  }) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) {
      debugPrint('saveJournalEntry: no authenticated user');
      return false;
    }

    try {
      final data = await _supabase.from('journal_entries').insert({
        'user_id': userId,
        'content': content,
        'prompt_used': prompt,
        'dominant_emotion': emotion,
        'tags': tags ?? [],
        'word_count': content.split(' ').length,
      }).select().single();

      final entry = JournalEntry.fromJson(data);
      _journalEntries.insert(0, entry);

      // Reload profile to get updated count
      await _loadProfile(userId);
      _addXp(XpRewards.journalEntry);
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Error saving journal entry: $e');
      return false;
    }
  }

  /// Sube una nota de voz al bucket PRIVADO y crea la entrada de diario (tipo voz).
  Future<bool> saveVoiceNote({
    required String localFilePath,
    required int durationSeconds,
    String? emotion,
  }) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return false;
    try {
      final ext = localFilePath.contains('.') ? localFilePath.split('.').last : 'm4a';
      final path = '$userId/${const Uuid().v4()}.$ext';
      await _supabase.storage.from('voice-notes').upload(
            path,
            File(localFilePath),
            fileOptions: const FileOptions(upsert: false),
          );
      final data = await _supabase.from('journal_entries').insert({
        'user_id': userId,
        'content': '',
        'dominant_emotion': emotion,
        'tags': [],
        'word_count': 0,
        'note_type': 'voice',
        'audio_path': path,
        'duration_seconds': durationSeconds,
      }).select().single();

      _journalEntries.insert(0, JournalEntry.fromJson(data));
      await _loadProfile(userId);
      _addXp(XpRewards.journalEntry);
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Error saving voice note: $e');
      return false;
    }
  }

  /// URL firmada (temporal, 1h) para reproducir una nota de voz privada.
  Future<String?> getVoiceNoteSignedUrl(String audioPath) async {
    try {
      return await _supabase.storage
          .from('voice-notes')
          .createSignedUrl(audioPath, 3600);
    } catch (e) {
      debugPrint('Error signing voice url: $e');
      return null;
    }
  }

  // ============ CHAT ============
  Future<void> startNewConversation() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;

    try {
      final data = await _supabase.from('chat_conversations').insert({
        'user_id': userId,
        'initial_emotion': _todayCheckin?.primaryEmotion,
      }).select().single();

      final conv = ChatConversation.fromJson(data);
      _conversations.insert(0, conv);
      _currentConversationId = conv.id;
      _currentMessages = [];

      // Welcome message
      final welcomeContent = _getWelcomeMessage();
      final welcomeData = await _supabase.from('chat_messages').insert({
        'conversation_id': conv.id,
        'user_id': userId,
        'role': 'assistant',
        'content': welcomeContent,
      }).select().single();

      _currentMessages.add(ChatMessage.fromJson(welcomeData));
      notifyListeners();
    } catch (e) {
      debugPrint('Error starting conversation: $e');
      rethrow;
    }
  }

  Future<void> loadConversationMessages(String conversationId) async {
    try {
      final data = await _supabase
          .from('chat_messages')
          .select()
          .eq('conversation_id', conversationId)
          .order('created_at');
      _currentMessages =
          (data as List).map((e) => ChatMessage.fromJson(e)).toList();
      _currentConversationId = conversationId;
      notifyListeners();
    } catch (e) {
      debugPrint('Error loading messages: $e');
    }
  }

  Future<void> sendMessage(String content) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;

    if (_currentConversationId == null) await startNewConversation();

    try {
      // Save user message
      final userMsgData = await _supabase.from('chat_messages').insert({
        'conversation_id': _currentConversationId,
        'user_id': userId,
        'role': 'user',
        'content': content,
      }).select().single();

      _currentMessages.add(ChatMessage.fromJson(userMsgData));
      notifyListeners();

      // Si es el primer mensaje del usuario, titulamos la conversación con él
      // (así el historial es legible). Solo una vez por conversación.
      final userMsgCount =
          _currentMessages.where((m) => m.role == 'user').length;
      if (userMsgCount == 1 && _currentConversationId != null) {
        final trimmed = content.trim();
        final title =
            trimmed.length > 48 ? '${trimmed.substring(0, 48)}…' : trimmed;
        try {
          await _supabase
              .from('chat_conversations')
              .update({'title': title}).eq('id', _currentConversationId!);
          await _loadConversations(userId);
        } catch (_) {/* no crítico */}
      }

      // Generate AI response via OpenAI
      final responseContent = await _getOpenAIResponse(content);

      final assistantMsgData = await _supabase.from('chat_messages').insert({
        'conversation_id': _currentConversationId,
        'user_id': userId,
        'role': 'assistant',
        'content': responseContent,
      }).select().single();

      _currentMessages.add(ChatMessage.fromJson(assistantMsgData));

      // Update conversation message count
      await _supabase.from('chat_conversations').update({
        'message_count': _currentMessages.length,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', _currentConversationId!);

      notifyListeners();
    } catch (e) {
      debugPrint('Error sending message: $e');
      rethrow;
    }
  }

  String _getWelcomeMessage() {
    final name = userName;
    if (_todayCheckin != null) {
      return 'Hola, $name. Vi que hoy registraste cómo te sentís. ¿Querés contarme más sobre eso?';
    }
    return 'Hola, $name. ¿Cómo estás hoy? Contame lo que necesites, estoy acá para escucharte.';
  }

  /// Personalidad por defecto si no se pudo leer la config del admin.
  static const String _defaultAiPrompt =
      'Sos el asistente de bienestar de B2Better, para acompañar a emprendedores. '
      'Hablás en español rioplatense (vos, querés, sentís), cálido y cercano, como un mentor '
      'que escucha de verdad y ayuda a avanzar. Validá en una frase breve lo que la persona '
      'siente (sin sonar a manual ni repetir lo que dijo) y aportá algo útil: una perspectiva, '
      'un reencuadre o un paso concreto y chico. Preguntá como mucho una sola cosa, y solo si '
      'de verdad ayuda. Respuestas cortas y humanas (2 a 5 oraciones), sin listas largas ni '
      'sermones. Sos una IA, no un profesional de salud mental; no des diagnósticos. Ante '
      'señales de crisis sugerí ayuda profesional y el botón de apoyo de la app.';

  /// Carga (una vez por sesión) la config del asistente y la base de
  /// conocimiento editables desde el admin (app_config + ai_knowledge).
  Future<void> _loadAiSettings() async {
    if (_aiSettingsLoaded) return;
    try {
      final cfg = await _supabase
          .from('app_config')
          .select('key, value')
          .inFilter('key', ['ai_system_prompt', 'ai_model', 'ai_temperature']);
      for (final r in cfg as List) {
        _aiConfig[r['key'] as String] = (r['value'] ?? '') as String;
      }
      final kb = await _supabase
          .from('ai_knowledge')
          .select('title, content, category')
          .eq('is_active', true)
          .order('priority', ascending: false)
          .limit(40);
      _aiKnowledge = List<Map<String, dynamic>>.from(kb as List);
      _aiSettingsLoaded = true;
    } catch (e) {
      debugPrint('AI settings load failed (uso defaults): $e');
      // No marcamos loaded para reintentar en el próximo mensaje.
    }
  }

  Future<String> _getOpenAIResponse(String userMessage) async {
    try {
      await _loadAiSettings();

      final base = (_aiConfig['ai_system_prompt']?.trim().isNotEmpty ?? false)
          ? _aiConfig['ai_system_prompt']!.trim()
          : _defaultAiPrompt;
      final model = (_aiConfig['ai_model']?.trim().isNotEmpty ?? false)
          ? _aiConfig['ai_model']!.trim()
          : 'gpt-4o-mini';
      final temperature = double.tryParse(_aiConfig['ai_temperature'] ?? '') ?? 0.7;

      // Contexto del usuario para personalizar.
      final ctx = StringBuffer('Contexto del usuario: se llama $userName.');
      if (_todayCheckin != null) {
        ctx.write(' Hoy registró sentirse "${_todayCheckin!.primaryEmotion}" '
            '(energía ${_todayCheckin!.energyLevel}/5, estrés ${_todayCheckin!.stressLevel}/5).');
      } else if (_profile?.currentMood != null) {
        ctx.write(' Su ánimo reciente: "${_profile!.currentMood}".');
      }
      if (_profile?.pressureTypes.isNotEmpty ?? false) {
        ctx.write(' Lo que más le pesa: ${_profile!.pressureTypes.join(", ")}.');
      }

      // Base de conocimiento (acotada para controlar tokens).
      final kbBuf = StringBuffer();
      for (final k in _aiKnowledge) {
        final line = '- (${k['category'] ?? 'General'}) ${k['title']}: ${k['content']}\n';
        if (kbBuf.length + line.length > 3500) break;
        kbBuf.write(line);
      }

      final systemContent = StringBuffer(base)..write('\n\n$ctx');
      if (kbBuf.isNotEmpty) {
        systemContent.write('\n\nBase de conocimiento de B2Better (usala con naturalidad, no la cites):\n$kbBuf');
      }

      final messages = <Map<String, String>>[
        {'role': 'system', 'content': systemContent.toString()},
      ];

      // Historial reciente (últimos 20 mensajes) para mantener contexto.
      final recentMessages = _currentMessages.length > 20
          ? _currentMessages.sublist(_currentMessages.length - 20)
          : _currentMessages;
      for (final msg in recentMessages) {
        messages.add({
          'role': msg.role == 'user' ? 'user' : 'assistant',
          'content': msg.content,
        });
      }
      messages.add({'role': 'user', 'content': userMessage});

      // La clave de OpenAI vive en el servidor (Supabase Vault). La app llama
      // a la función `ai_proxy`, que reenvía la petición a OpenAI.
      final data = await _supabase.rpc('ai_proxy', params: {
        'p_payload': {
          'model': model,
          'messages': messages,
          'max_tokens': 320,
          'temperature': temperature,
        },
      });

      final content = data?['choices']?[0]?['message']?['content'];
      if (content is String && content.trim().isNotEmpty) {
        return content;
      }
      debugPrint('ai_proxy returned no content: $data');
      return _getFallbackResponse(userMessage);
    } catch (e) {
      debugPrint('ai_proxy request failed: $e');
      return _getFallbackResponse(userMessage);
    }
  }

  String _getFallbackResponse(String userMessage) {
    final lower = userMessage.toLowerCase();
    if (lower.contains('estres') || lower.contains('presion') || lower.contains('presión')) {
      return 'Parece que estás cargando bastante presión. ¿Querés que hagamos una pausa juntos? A veces 2 minutos de respiración pueden cambiar cómo te sentís.';
    }
    if (lower.contains('cansado') || lower.contains('agotado')) {
      return 'El agotamiento es una señal importante. No es debilidad, es información. ¿Cuándo fue la última vez que te tomaste un descanso real?';
    }
    if (lower.contains('miedo') || lower.contains('fracaso')) {
      return 'El miedo al fracaso es algo que casi todos los emprendedores sienten. Lo importante es que lo estés reconociendo. ¿Qué te preocupa concretamente?';
    }
    return 'Gracias por compartir eso conmigo. Lo que sentís es válido. ¿Querés que profundicemos un poco más?';
  }

  // ============ TOOL USAGE ============
  Future<void> saveTestResult({
    required String testType,
    required String severity,
    required int severityScore,
    required Map<String, dynamic> scores,
    required List<dynamic> answers,
  }) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;
    try {
      await _supabase.from('test_results').insert({
        'user_id': userId,
        'test_type': testType,
        'severity': severity,
        'severity_score': severityScore,
        'scores': scores,
        'answers': answers,
      });
    } catch (e) {
      debugPrint('Error saving test result: $e');
    }
  }

  /// Historial de un tipo de test (más reciente primero), para mostrarle al
  /// usuario su evolución (si mejoró o empeoró respecto a tomas anteriores).
  Future<List<Map<String, dynamic>>> getTestHistory(String testType,
      {int limit = 20}) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return [];
    try {
      final data = await _supabase
          .from('test_results')
          .select('id, severity, severity_score, scores, created_at')
          .eq('user_id', userId)
          .eq('test_type', testType)
          .order('created_at', ascending: false)
          .limit(limit);
      return List<Map<String, dynamic>>.from(data as List);
    } catch (e) {
      debugPrint('Error loading test history: $e');
      return [];
    }
  }

  Future<void> saveToolUsage({
    required String toolId,
    required String toolCategory,
    int? durationSeconds,
    bool completed = false,
    String? emotionBefore,
    int? stressBefore,
  }) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;

    try {
      await _supabase.from('tool_usage').insert({
        'user_id': userId,
        'tool_id': toolId,
        'tool_category': toolCategory,
        'duration_seconds': durationSeconds,
        'completed': completed,
        'emotion_before': emotionBefore,
        'stress_before': stressBefore,
      });

      // Update total tools used
      await _supabase.from('profiles').update({
        'total_tools_used': (_profile?.totalToolsUsed ?? 0) + 1,
        'last_active_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', userId);

      await _loadProfile(userId);
      _addXp(XpRewards.toolCompleted);
    } catch (e) {
      debugPrint('Error saving tool usage: $e');
    }
  }

  // ============ ROUTINE COMPLETIONS ============
  Future<void> saveRoutineCompletion({
    required String routineId,
    required int completedSteps,
    required int totalSteps,
    required bool completed,
  }) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;

    try {
      await _supabase.from('routine_completions').insert({
        'user_id': userId,
        'routine_id': routineId,
        'completed_steps': completedSteps,
        'total_steps': totalSteps,
        'completed': completed,
      });
    } catch (e) {
      debugPrint('Error saving routine completion: $e');
    }
  }

  // ============ FAVORITES ============
  Future<void> toggleFavoriteTool(String toolId) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;

    try {
      // Check if already favorited
      final existing = await _supabase
          .from('favorite_tools')
          .select()
          .eq('user_id', userId)
          .eq('tool_id', toolId);

      if ((existing as List).isNotEmpty) {
        await _supabase
            .from('favorite_tools')
            .delete()
            .eq('user_id', userId)
            .eq('tool_id', toolId);
      } else {
        await _supabase.from('favorite_tools').insert({
          'user_id': userId,
          'tool_id': toolId,
        });
      }
      notifyListeners();
    } catch (e) {
      debugPrint('Error toggling favorite: $e');
    }
  }

  Future<bool> isToolFavorite(String toolId) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return false;

    try {
      final data = await _supabase
          .from('favorite_tools')
          .select()
          .eq('user_id', userId)
          .eq('tool_id', toolId);
      return (data as List).isNotEmpty;
    } catch (e) {
      return false;
    }
  }

  // ============ PROFILE UPDATE ============
  Future<void> updateProfile({
    String? fullName,
    String? preferredCompanionStyle,
    bool? morningReminder,
    bool? eveningReminder,
    String? theme,
    String? avatarUrl,
  }) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;

    final updates = <String, dynamic>{
      'updated_at': DateTime.now().toIso8601String(),
    };
    if (fullName != null) updates['full_name'] = fullName;
    if (preferredCompanionStyle != null) {
      updates['preferred_companion_style'] = preferredCompanionStyle;
    }
    if (morningReminder != null) updates['morning_reminder'] = morningReminder;
    if (eveningReminder != null) updates['evening_reminder'] = eveningReminder;
    if (theme != null) updates['theme'] = theme;
    if (avatarUrl != null) updates['avatar_url'] = avatarUrl;

    try {
      await _supabase.from('profiles').update(updates).eq('id', userId);
      await _loadProfile(userId);
      notifyListeners();
    } catch (e) {
      debugPrint('Error updating profile: $e');
      rethrow;
    }
  }

  // ============ COMMUNITY VALIDATION ============

  /// Submit validation. If URL provided → auto-approve. Else → pending manual review.
  Future<bool> submitCommunityValidation({
    String? url,
    String? answer,
  }) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return false;

    final hasUrl = url != null && url.trim().isNotEmpty;
    // Auto-approve if URL is provided, else pending manual review
    final status = hasUrl ? 'approved' : 'pending';

    try {
      await _supabase.from('profiles').update({
        'validation_status': status,
        'validation_url': hasUrl ? url.trim() : null,
        'validation_answer': answer?.trim().isEmpty ?? true ? null : answer!.trim(),
        'validation_submitted_at': DateTime.now().toIso8601String(),
        'validation_rejection_reason': null,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', userId);

      await _loadProfile(userId);
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Error submitting validation: $e');
      return false;
    }
  }

  /// Upload avatar image to Supabase storage and update profile
  Future<String?> uploadAvatar(Uint8List bytes) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return null;

    try {
      final fileName = 'avatar_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final path = '$userId/$fileName';

      await _supabase.storage
          .from('avatars')
          .uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg'),
          );

      final publicUrl = _supabase.storage.from('avatars').getPublicUrl(path);

      // Add cache-buster so the UI refetches the new image
      final urlWithBust = '$publicUrl?v=${DateTime.now().millisecondsSinceEpoch}';

      await updateProfile(avatarUrl: urlWithBust);
      return urlWithBust;
    } catch (e) {
      debugPrint('Error uploading avatar: $e');
      return null;
    }
  }

  // ============ INSIGHTS ============
  Map<String, int> get emotionCounts {
    final counts = <String, int>{};
    for (final checkin in _checkins) {
      counts[checkin.primaryEmotion] =
          (counts[checkin.primaryEmotion] ?? 0) + 1;
    }
    return counts;
  }

  double get averageStress {
    if (_checkins.isEmpty) return 0;
    return _checkins.map((c) => c.stressLevel).reduce((a, b) => a + b) /
        _checkins.length;
  }

  double get averageEnergy {
    if (_checkins.isEmpty) return 0;
    return _checkins.map((c) => c.energyLevel).reduce((a, b) => a + b) /
        _checkins.length;
  }

  List<Checkin> get thisWeekCheckins {
    final now = DateTime.now();
    final weekStart = now.subtract(Duration(days: now.weekday - 1));
    return _checkins.where((c) => c.createdAt.isAfter(weekStart)).toList();
  }

  List<Checkin> get lastMonthCheckins {
    final thirtyDaysAgo = DateTime.now().subtract(const Duration(days: 30));
    return _checkins.where((c) => c.createdAt.isAfter(thirtyDaysAgo)).toList();
  }

  // ============ FINANCE ============

  final _financeService = FinanceService.instance;

  Future<void> _loadFinancialData() async {
    try {
      await Future.wait([
        _loadFinancialAccounts(),
        _loadFinancialTransactions(),
        _loadCustomCategories(),
      ]);
    } catch (e) {
      debugPrint('Error loading financial data: $e');
    }
  }

  Future<void> _loadFinancialAccounts() async {
    _financialAccounts = await _financeService.loadAccounts();
  }

  Future<void> _loadFinancialTransactions() async {
    _financialTransactions = await _financeService.loadTransactions();
  }

  Future<void> _loadCustomCategories() async {
    _customCategories = await _financeService.loadCustomCategories();
  }

  Future<CustomCategory?> createCustomCategory({
    required String type,
    required String label,
    required int iconCode,
    required int color,
  }) async {
    final cat = await _financeService.createCustomCategory(
      type: type,
      label: label,
      iconCode: iconCode,
      color: color,
    );
    if (cat != null) {
      _customCategories.add(cat);
      notifyListeners();
    }
    return cat;
  }

  Future<bool> deleteCustomCategory(String id) async {
    final ok = await _financeService.deleteCustomCategory(id);
    if (ok) {
      _customCategories.removeWhere((c) => c.id == id);
      notifyListeners();
    }
    return ok;
  }

  Future<void> refreshFinancialData() async {
    await _loadFinancialData();
    notifyListeners();
  }

  Future<FinancialAccount?> createFinancialAccount({
    required String name,
    required String accountType,
    String currency = 'ARS',
    double initialBalance = 0,
    String? color,
  }) async {
    final account = await _financeService.createAccount(
      name: name,
      accountType: accountType,
      currency: currency,
      initialBalance: initialBalance,
      color: color,
    );
    if (account != null) {
      _financialAccounts.add(account);
      _addXp(XpRewards.accountCreated);
      notifyListeners();
    }
    return account;
  }

  Future<bool> deleteFinancialAccount(String accountId) async {
    final ok = await _financeService.deleteAccount(accountId);
    if (ok) {
      _financialAccounts.removeWhere((a) => a.id == accountId);
      notifyListeners();
    }
    return ok;
  }

  Future<FinancialTransaction?> createFinancialTransaction({
    required String accountId,
    required String type,
    required double amount,
    required String category,
    String? description,
    String? receiptImageUrl,
    bool isFromScan = false,
    DateTime? transactionDate,
    String currency = 'ARS',
  }) async {
    final tx = await _financeService.createTransaction(
      accountId: accountId,
      type: type,
      amount: amount,
      category: category,
      description: description,
      receiptImageUrl: receiptImageUrl,
      isFromScan: isFromScan,
      emotionalContext: _todayCheckin?.primaryEmotion,
      transactionDate: transactionDate,
      currency: currency,
    );
    if (tx != null) {
      _financialTransactions.insert(0, tx);
      // Refresh accounts to get updated balance from trigger
      await _loadFinancialAccounts();
      _addXp(isFromScan ? XpRewards.receiptScan : XpRewards.transaction);
      notifyListeners();
    }
    return tx;
  }

  Future<bool> deleteFinancialTransaction(String transactionId) async {
    final ok = await _financeService.deleteTransaction(transactionId);
    if (ok) {
      _financialTransactions.removeWhere((t) => t.id == transactionId);
      await _loadFinancialAccounts();
      notifyListeners();
    }
    return ok;
  }

  Future<bool> updateFinancialTransaction({
    required String transactionId,
    String? type,
    double? amount,
    String? category,
    String? description,
    String? accountId,
    DateTime? transactionDate,
  }) async {
    final ok = await _financeService.updateTransaction(
      transactionId: transactionId,
      type: type,
      amount: amount,
      category: category,
      description: description,
      accountId: accountId,
      transactionDate: transactionDate,
    );
    if (ok) {
      await _loadFinancialData();
      notifyListeners();
    }
    return ok;
  }

  Future<Map<String, dynamic>?> scanReceipt(dynamic imageBytes) async {
    return _financeService.scanReceipt(imageBytes);
  }

  Future<String> getFinancialAdvice() async {
    final thirtyDaysAgo = DateTime.now().subtract(const Duration(days: 30));
    final recentTx = _financialTransactions
        .where((t) => !t.transactionDate.isBefore(thirtyDaysAgo))
        .toList();

    // Get financial pressure from recent deep check-ins
    int? financialPressure;
    String? emotionalContext;
    if (_checkins.isNotEmpty) {
      emotionalContext = _checkins.first.primaryEmotion;
      final deepCheckins = _checkins.where((c) => c.isDeep).toList();
      if (deepCheckins.isNotEmpty) {
        financialPressure = deepCheckins.first.financialPressure;
      }
    }

    return _financeService.getFinancialAdvice(
      transactions: recentTx,
      emotionalContext: emotionalContext,
      financialPressure: financialPressure,
    );
  }

  // ============ COMMUNITY ============

  final _communityService = CommunityService.instance;

  Future<void> loadCommunityData() async {
    await Future.wait([
      _loadCommunityPosts(),
      _loadCommunityStories(),
      _loadFollowedUserIds(),
    ]);
    notifyListeners();
  }

  /// Hidrata desde el servidor a quién sigue el usuario, para que el estado
  /// "sigo/no sigo" sea correcto y persista entre sesiones.
  Future<void> _loadFollowedUserIds() async {
    try {
      final ids = await _communityService.getFollowedUserIds();
      _followedUserIds
        ..clear()
        ..addAll(ids);
    } catch (_) {/* no crítico */}
  }

  /// ¿El usuario actual sigue a [userId]? (fuente de verdad para la UI)
  bool isFollowingUser(String userId) => _followedUserIds.contains(userId);

  Future<void> _loadCommunityPosts({String? category}) async {
    try {
      final posts = await _communityService.loadPosts(
        category: category ?? _selectedCommunityCategory,
      );
      _communityPosts =
          posts.where((p) => !_blockedUserIds.contains(p.userId)).toList();
    } catch (e) {
      debugPrint('Error loading community posts: $e');
    }
  }

  Future<void> _loadCommunityStories() async {
    try {
      final stories = await _communityService.loadStories();
      _communityStories =
          stories.where((s) => !_blockedUserIds.contains(s.userId)).toList();
    } catch (e) {
      debugPrint('Error loading stories: $e');
    }
  }

  Future<void> refreshCommunityPosts({String? category, bool append = false}) async {
    if (!append) {
      final posts = await _communityService.loadPosts(
        category: category ?? _selectedCommunityCategory,
      );
      _communityPosts =
          posts.where((p) => !_blockedUserIds.contains(p.userId)).toList();
    } else {
      final more = await _communityService.loadPosts(
        category: category ?? _selectedCommunityCategory,
        offset: _communityPosts.length,
      );
      _communityPosts
          .addAll(more.where((p) => !_blockedUserIds.contains(p.userId)));
    }
    notifyListeners();
  }

  Future<void> togglePostLike(String postId) async {
    // Optimistic update
    final index = _communityPosts.indexWhere((p) => p.id == postId);
    if (index == -1) return;

    final post = _communityPosts[index];
    final wasLiked = post.isLikedByMe;

    _communityPosts[index] = post.copyWith(
      isLikedByMe: !wasLiked,
      likesCount: wasLiked ? post.likesCount - 1 : post.likesCount + 1,
    );
    notifyListeners();

    // Server call
    await _communityService.toggleLike(postId);
  }

  Future<void> toggleFollowUser(String userId) async {
    final wasFollowed = _followedUserIds.contains(userId);

    // Optimistic update — SIEMPRE actualiza el set (esté o no cacheado el user)
    if (wasFollowed) {
      _followedUserIds.remove(userId);
    } else {
      _followedUserIds.add(userId);
    }
    final index = _communityUsers.indexWhere((u) => u.id == userId);
    if (index != -1) {
      final user = _communityUsers[index];
      _communityUsers[index] = user.copyWith(
        isFollowedByMe: !wasFollowed,
        followersCount:
            (user.followersCount + (wasFollowed ? -1 : 1)).clamp(0, 1 << 30),
      );
    }
    notifyListeners();

    // Server call — reconciliar con el estado real que devuelve el backend
    final nowFollowing = await _communityService.toggleFollow(userId);
    if (nowFollowing != !wasFollowed) {
      if (nowFollowing) {
        _followedUserIds.add(userId);
      } else {
        _followedUserIds.remove(userId);
      }
      if (index != -1) {
        _communityUsers[index] =
            _communityUsers[index].copyWith(isFollowedByMe: nowFollowing);
      }
      notifyListeners();
    }
  }

  Future<List<CommunityComment>> getCommentsForPost(String postId) async {
    return _communityService.loadComments(postId);
  }

  Future<void> addCommentToPost(String postId, String content) async {
    final comment = await _communityService.addComment(postId, content);
    if (comment != null) {
      // Update post comment count locally
      final index = _communityPosts.indexWhere((p) => p.id == postId);
      if (index != -1) {
        final post = _communityPosts[index];
        _communityPosts[index] = post.copyWith(
          commentsCount: post.commentsCount + 1,
        );
      }
      notifyListeners();
    }
  }

  Future<void> createCommunityPost(String content, {List<String>? imageUrls, String? emotion, String? category}) async {
    final post = await _communityService.createPost(
      content: content,
      imageUrls: imageUrls,
      emotion: emotion,
      category: category,
    );
    if (post != null) {
      _communityPosts.insert(0, post);
      notifyListeners();
    }
  }

  // ── Moderación de contenido (Apple 1.2 - UGC) ──
  Set<String> get blockedUserIds => _blockedUserIds;
  bool isUserBlocked(String userId) => _blockedUserIds.contains(userId);

  Future<void> loadBlockedUsers() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;
    try {
      final data = await _supabase
          .from('blocked_users')
          .select('blocked_id')
          .eq('blocker_id', userId);
      _blockedUserIds
        ..clear()
        ..addAll((data as List).map((e) => e['blocked_id'] as String));
      notifyListeners();
    } catch (e) {
      debugPrint('Error loading blocked users: $e');
    }
  }

  Future<bool> blockUser(String blockedUserId) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null || blockedUserId == userId) return false;
    try {
      await _supabase.from('blocked_users').insert({
        'blocker_id': userId,
        'blocked_id': blockedUserId,
      });
      _blockedUserIds.add(blockedUserId);
      // Quitar de las vistas en memoria el contenido del usuario bloqueado.
      _communityPosts.removeWhere((p) => p.userId == blockedUserId);
      _communityStories.removeWhere((s) => s.userId == blockedUserId);
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Error blocking user: $e');
      return false;
    }
  }

  Future<bool> unblockUser(String blockedUserId) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return false;
    try {
      await _supabase
          .from('blocked_users')
          .delete()
          .eq('blocker_id', userId)
          .eq('blocked_id', blockedUserId);
      _blockedUserIds.remove(blockedUserId);
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Error unblocking user: $e');
      return false;
    }
  }

  /// Reporta contenido. contentType: 'post' | 'comment' | 'story' | 'user'.
  Future<bool> reportContent({
    required String contentType,
    required String contentId,
    String? reason,
  }) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return false;
    try {
      await _supabase.from('content_reports').insert({
        'reporter_id': userId,
        'content_type': contentType,
        'content_id': contentId,
        'reason': reason,
      });
      return true;
    } catch (e) {
      debugPrint('Error reporting content: $e');
      return false;
    }
  }

  Future<CommunityUser?> getCommunityUser(String userId) async {
    // Check cache first
    try {
      return _communityUsers.firstWhere((u) => u.id == userId);
    } catch (_) {
      // Load from server
      final user = await _communityService.loadUserProfile(userId);
      if (user != null) {
        _communityUsers.add(user);
      }
      return user;
    }
  }

  Future<List<CommunityPost>> getPostsByUser(String userId) async {
    return _communityService.loadPostsByUser(userId);
  }

  Future<void> createCommunityStory(String textOverlay, {String? imageUrl}) async {
    final story = await _communityService.createStory(textOverlay: textOverlay, imageUrl: imageUrl);
    if (story != null) {
      _communityStories.insert(0, story);
      notifyListeners();
    }
  }

  void markStoryViewed(String storyId) {
    final index = _communityStories.indexWhere((s) => s.id == storyId);
    if (index == -1) return;
    _communityStories[index] = _communityStories[index].copyWith(isViewed: true);
    notifyListeners();
  }
}
