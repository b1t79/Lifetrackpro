import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/calendar/v3.dart' as calendar;
import 'package:googleapis/tasks/v1.dart' as gtasks;
import 'package:googleapis_auth/googleapis_auth.dart' as auth;
import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';

class FirebaseService {
  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: [
      calendar.CalendarApi.calendarEventsScope,
      calendar.CalendarApi.calendarReadonlyScope,
      gtasks.TasksApi.tasksScope,
    ],
  );

  // ── Auth ─────────────────────────────────────────────────
  static Stream<User?> get authStateChanges => _auth.authStateChanges();
  static User? get currentUser => _auth.currentUser;

  static Future<UserCredential?> signInWithGoogle() async {
    try {
      // Step 1 — show the native Android account picker (not a browser tab).
      // This avoids the "missing initial state" / sessionStorage error that
      // occurs when signInWithProvider opens a Chrome Custom Tab redirect.
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
      if (googleUser == null) return null; // user cancelled

      // Step 2 — exchange the account for OAuth tokens
      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;

      // Step 3 — wrap in a Firebase credential and sign in
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );
      return await _auth.signInWithCredential(credential);
    } catch (e) {
      print('Google Sign-In error: $e');
      return null;
    }
  }

  static Future<void> signOut() async => await _auth.signOut();

  // ── Helpers ───────────────────────────────────────────────
  static String get uid => _auth.currentUser?.uid ?? '';

  static String get todayKey {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  static String dateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static String get monthKey {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}';
  }

  static DocumentReference get _userDoc =>
      _db.collection('users').doc(uid);

  // ── Profile ───────────────────────────────────────────────
  static Future<void> saveProfile(Map<String, dynamic> profile) async {
    await _userDoc.set({'profile': profile}, SetOptions(merge: true));
  }

  static Stream<DocumentSnapshot> get profileStream => _userDoc.snapshots();

  static Future<DocumentSnapshot> getProfile() => _userDoc.get();

  // ── Nutrition ─────────────────────────────────────────────
  static CollectionReference get mealsToday =>
      _userDoc.collection('nutrition').doc(todayKey).collection('meals');

  static Future<void> logMeal(Map<String, dynamic> meal) async {
    await mealsToday.add({...meal, 'timestamp': FieldValue.serverTimestamp()});
  }

  static Future<void> deleteMeal(String mealId) async {
    await mealsToday.doc(mealId).delete();
  }

  static Stream<QuerySnapshot> get todayMeals =>
      mealsToday.orderBy('timestamp').snapshots();

  // ── Telemetry ─────────────────────────────────────────────
  static DocumentReference _telemetryDoc(String key) =>
      _userDoc.collection('telemetry').doc(key);

  static Stream<DocumentSnapshot> get todayTelemetry =>
      _telemetryDoc(todayKey).snapshots();

  /// Add ml to today's hydration total (incremental — safe for concurrent writes)
  static Future<void> addHydration(double ml) async {
    await _telemetryDoc(todayKey).set({
      'hydrationMl': FieldValue.increment(ml),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  /// Overwrite today's step count (called from pedometer on a debounced timer)
  static Future<void> updateSteps(int steps) async {
    await _telemetryDoc(todayKey).set({
      'steps': steps,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  /// Write any single field to today's telemetry doc — used for stepsBaseline
  static Future<void> updateTelemetryField(String field, dynamic value) async {
    await _telemetryDoc(todayKey).set(
      {field: value, 'updatedAt': FieldValue.serverTimestamp()},
      SetOptions(merge: true),
    );
  }

  /// Last 7 days of telemetry for the bar chart
  static Future<List<Map<String, dynamic>>> getLast7DaysTelemetry() async {
    final results = <Map<String, dynamic>>[];
    final now = DateTime.now();
    for (int i = 6; i >= 0; i--) {
      final day  = now.subtract(Duration(days: i));
      final key  = dateKey(day);
      final snap = await _telemetryDoc(key).get();
      final data = snap.data() as Map<String, dynamic>? ?? {};
      results.add({
        'key'        : key,
        'day'        : day,
        'steps'      : (data['steps'] as num?)?.toInt() ?? 0,
        'hydrationMl': (data['hydrationMl'] as num?)?.toDouble() ?? 0.0,
      });
    }
    return results;
  }

  // ── Budget ────────────────────────────────────────────────
  static DocumentReference get _budgetDoc =>
      _userDoc.collection('budget').doc(monthKey);

  static CollectionReference get transactions =>
      _budgetDoc.collection('transactions');

  static Future<void> logTransaction(Map<String, dynamic> txn) async {
    await transactions.add({...txn, 'timestamp': FieldValue.serverTimestamp()});
  }

  static Future<void> deleteTransaction(String id) async {
    await transactions.doc(id).delete();
  }

  static Stream<QuerySnapshot> get allTransactions =>
      transactions.orderBy('timestamp', descending: true).snapshots();

  // ── Events ────────────────────────────────────────────────
  static CollectionReference get events => _userDoc.collection('events');

  static Future<void> addEvent(Map<String, dynamic> event) async {
    final docRef = await events.add({...event, 'createdAt': FieldValue.serverTimestamp()});
    
    // Push to Google Calendar
    try {
      final authClient = await _googleSignIn.authenticatedClient();
      if (authClient != null) {
        final calendarApi = calendar.CalendarApi(authClient);
        
        final date = event['date'] as String;
        final time = event['time'] as String;
        DateTime? startDateTime;
        if (time != '--:--') {
          startDateTime = DateTime.parse('${date}T$time:00');
        } else {
          startDateTime = DateTime.parse(date);
        }
        
        final gcalEvent = calendar.Event(
          summary: event['title'] as String?,
          description: event['notes'] as String?,
          start: calendar.EventDateTime(dateTime: startDateTime.toUtc()),
          end: calendar.EventDateTime(dateTime: startDateTime.add(const Duration(hours: 1)).toUtc()),
        );
        
        final created = await calendarApi.events.insert(gcalEvent, 'primary');
        await docRef.update({'gcalId': created.id});
      }
    } catch (e) {
      print('Google Calendar push error: $e');
    }
  }

  static Future<void> deleteEvent(String id) async {
    final doc = await events.doc(id).get();
    if (doc.exists) {
      final data = doc.data() as Map<String, dynamic>;
      final gcalId = data['gcalId'] as String?;
      if (gcalId != null) {
        try {
          final authClient = await _googleSignIn.authenticatedClient();
          if (authClient != null) {
            final calendarApi = calendar.CalendarApi(authClient);
            await calendarApi.events.delete('primary', gcalId);
          }
        } catch (e) {
          print('Google Calendar delete error: $e');
        }
      }
    }
    await events.doc(id).delete();
  }

  // ── Google Calendar Sync ──────────────────────────────────
  static Future<void> syncGoogleCalendar() async {
    try {
      final authClient = await _googleSignIn.authenticatedClient();
      if (authClient == null) return;
      
      final calendarApi = calendar.CalendarApi(authClient);
      
      final now = DateTime.now();
      final start = DateTime(now.year, now.month, now.day).toUtc();
      final end = start.add(const Duration(days: 7));
      
      final eventsList = await calendarApi.events.list(
        'primary',
        timeMin: start,
        timeMax: end,
        singleEvents: true,
        orderBy: 'startTime',
      );
      
      final gcalItems = eventsList.items ?? [];
      
      for (final gEvent in gcalItems) {
        final title = gEvent.summary ?? 'Busy';
        final startDateTime = gEvent.start?.dateTime ?? gEvent.start?.date;
        if (startDateTime == null) continue;
        
        final localStart = startDateTime.toLocal();
        final date = dateKey(localStart);
        final time = gEvent.start?.dateTime != null 
            ? '${localStart.hour.toString().padLeft(2, '0')}:${localStart.minute.toString().padLeft(2, '0')}'
            : '--:--';
        
        final existingQuery = await events.where('gcalId', isEqualTo: gEvent.id).get();
        if (existingQuery.docs.isEmpty) {
          await events.add({
            'type': 'MEETING',
            'emoji': '📅',
            'title': title,
            'date': date,
            'time': time,
            'notes': gEvent.description ?? '',
            'priority': 'MED',
            'color': 0xFF2196F3,
            'done': false,
            'gcalId': gEvent.id,
            'createdAt': FieldValue.serverTimestamp(),
          });
        } else {
          await existingQuery.docs.first.reference.update({
            'title': title,
            'date': date,
            'time': time,
            'notes': gEvent.description ?? '',
          });
        }
      }
    } catch (e) {
      print('Google Calendar sync error: $e');
    }
  }

  // ── Google Tasks Sync ─────────────────────────────────────
  static Future<void> syncGoogleTasks() async {
    try {
      final authClient = await _googleSignIn.authenticatedClient();
      if (authClient == null) return;
      
      final tasksApi = gtasks.TasksApi(authClient);
      
      // '@default' refers to the user's primary task list.
      final tasksList = await tasksApi.tasks.list('@default', showCompleted: false);
      final gTasks = tasksList.items ?? [];
      
      for (final gTask in gTasks) {
        if (gTask.title == null || gTask.title!.isEmpty) continue;
        
        final title = gTask.title!;
        final dueDate = gTask.due != null ? DateTime.parse(gTask.due!).toLocal() : DateTime.now();
        final date = dateKey(dueDate);
        
        // Check if we already synced this task
        final existingQuery = await events.where('gtaskId', isEqualTo: gTask.id).get();
        if (existingQuery.docs.isEmpty) {
          
          // Try to extract cost from title like "Banana - Time 5 (₹30)"
          double? cost;
          final regex = RegExp(r'\([^\d]*(\d+(?:\.\d+)?)\)');
          final match = regex.firstMatch(title);
          if (match != null) {
            cost = double.tryParse(match.group(1)!);
          }
          
          await events.add({
            'type': 'TASK',
            'emoji': '📋',
            'title': title,
            'date': date,
            'time': '--:--',
            'notes': gTask.notes ?? '',
            'priority': 'MED',
            'color': 0xFFFF9800, // C.orange equivalent
            'done': false,
            'gtaskId': gTask.id,
            'cost': cost,
            'createdAt': FieldValue.serverTimestamp(),
          });
        } else {
          await existingQuery.docs.first.reference.update({
            'title': title,
            'notes': gTask.notes ?? '',
          });
        }
      }
    } catch (e) {
      print('Google Tasks sync error: $e');
    }
  }

  static Future<void> completeGoogleTask(String gtaskId) async {
    try {
      final authClient = await _googleSignIn.authenticatedClient();
      if (authClient == null) return;
      
      final tasksApi = gtasks.TasksApi(authClient);
      final task = await tasksApi.tasks.get('@default', gtaskId);
      task.status = 'completed';
      await tasksApi.tasks.update(task, '@default', gtaskId);
    } catch (e) {
      print('Google Tasks complete error: $e');
    }
  }

  static Stream<QuerySnapshot> get upcomingEvents =>
      events.orderBy('createdAt', descending: false).snapshots();
}
