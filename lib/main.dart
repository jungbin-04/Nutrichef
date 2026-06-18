import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'firebase_options.dart';
import 'screens/calendar_screen.dart';
import 'screens/fridge_screen.dart';
import 'screens/recipe_screen.dart';
import 'screens/favorites_screen.dart';
import 'screens/home_screen.dart';
import 'services/gpt_service.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'services/notification_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'screens/splash_screen.dart';
import 'dart:async';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(
    SystemUiMode.manual,
    overlays: [SystemUiOverlay.top],  
  );
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  await FirebaseAuth.instance.signInAnonymously();
  await NotificationService.init();
  await NotificationService.requestPermission();
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();
    _hideNavBar();
    SystemChrome.setSystemUIChangeCallback((systemOverlaysAreVisible) async {
      if (systemOverlaysAreVisible) {
        _hideTimer?.cancel();
        _hideTimer = Timer(const Duration(seconds: 2), _hideNavBar);
      }
    });
  }

  void _hideNavBar() {
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: [SystemUiOverlay.top], // 상단바는 계속 표시
    );
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Nutrichef',
      theme: ThemeData(
        fontFamily: 'Dalmoori',
        colorScheme: ColorScheme(
          brightness: Brightness.light,
          primary: const Color(0xFF4A5E2F),
          onPrimary: const Color(0xFFF0E8CC),
          secondary: const Color(0xFFD4A830),
          onSecondary: const Color(0xFF2A1A0A),
          error: const Color(0xFFCC3030),
          onError: const Color(0xFFF0E8CC),
          surface: const Color(0xFFFAF5E4),
          onSurface: const Color(0xFF3A3020),
        ),
        scaffoldBackgroundColor: const Color(0xFFF0E8CC),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF4A5E2F),
          foregroundColor: Color(0xFFF0E8CC),
          centerTitle: true,
          elevation: 0,
          titleTextStyle: TextStyle(
            fontFamily: 'Dalmoori',
            fontSize: 16,
            color: Color(0xFFF0E8CC),
            fontWeight: FontWeight.bold,
          ),
        ),
        bottomNavigationBarTheme: const BottomNavigationBarThemeData(
          backgroundColor: Color(0xFF4A5E2F),
          selectedItemColor: Color(0xFFD4A830),
          unselectedItemColor: Color(0xFF8AA060),
          elevation: 0,
          selectedLabelStyle: TextStyle(
            fontFamily: 'Dalmoori',
            fontSize: 10,
          ),
          unselectedLabelStyle: TextStyle(
            fontFamily: 'Dalmoori',
            fontSize: 10,
          ),
        ),
        cardTheme: CardThemeData(
          color: const Color(0xFFFAF5E4),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: Color(0xFF3A3020), width: 2.5),
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF4A5E2F),
            foregroundColor: const Color(0xFFF0E8CC),
            textStyle: const TextStyle(
              fontFamily: 'Dalmoori',
              fontSize: 13,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: const BorderSide(color: Color(0xFF2A3E18), width: 1.5),
            ),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            foregroundColor: const Color(0xFF4A5E2F),
            textStyle: const TextStyle(
              fontFamily: 'Dalmoori',
              fontSize: 13,
            ),
          ),
        ),
        inputDecorationTheme: const InputDecorationTheme(
          filled: true,
          fillColor: Color(0xFFFFF8E8),
          border: OutlineInputBorder(
            borderSide: BorderSide(color: Color(0xFF3A3020), width: 1.5),
          ),
          enabledBorder: OutlineInputBorder(
            borderSide: BorderSide(color: Color(0xFF3A3020), width: 1.5),
          ),
          focusedBorder: OutlineInputBorder(
            borderSide: BorderSide(color: Color(0xFF4A5E2F), width: 2),
          ),
          hintStyle: TextStyle(
            fontFamily: 'Dalmoori',
            color: Color(0xFF8A7A4A),
          ),
          labelStyle: TextStyle(
            fontFamily: 'Dalmoori',
            color: Color(0xFF4A5E2F),
          ),
        ),
        dividerColor: const Color(0xFFB8A868),
        checkboxTheme: CheckboxThemeData(
          fillColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return const Color(0xFF4A5E2F);
            }
            return const Color(0xFFFAF5E4);
          }),
          side: const BorderSide(color: Color(0xFF4A5E2F), width: 2),
        ),
        radioTheme: RadioThemeData(
          fillColor: WidgetStateProperty.all(const Color(0xFF4A5E2F)),
        ),
        switchTheme: SwitchThemeData(
          thumbColor: WidgetStateProperty.all(const Color(0xFFF0E8CC)),
          trackColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return const Color(0xFF4A5E2F);
            }
            return const Color(0xFFC8C0A8);
          }),
        ),
        progressIndicatorTheme: const ProgressIndicatorThemeData(
          color: Color(0xFFD4A830),
          linearTrackColor: Color(0xFFE0D4A0),
        ),
        useMaterial3: true,
      ),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('ko', 'KR'),
      ],
      initialRoute: '/',
      routes: {
        '/': (context) => const SplashScreen(),
        '/main': (context) => const MainScreen(),
      },
    );
  }
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  String get _uid => FirebaseAuth.instance.currentUser!.uid;
  int _selectedIndex = 0;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final Map<DateTime, String> _nutritionSummary = {};
  final Map<DateTime, Map<String, List<String>>> _dietData = {};
  final Map<DateTime, Map<String, dynamic>> _goalsData = {};
  Map<String, dynamic> _profile = {};
  int _calendarRefreshTrigger = 0;

  // 즐겨찾기 목록
  List<Map<String, dynamic>> _favorites = [];
  List<String> _fridgeIngredients = [];

  @override
  void initState() {
    super.initState();
    _loadFavorites();
    _loadNutritionSummary();
    _loadFridgeIngredients();
  }

  Future<void> _loadFavorites() async {
    final snapshot = await _firestore.collection('users').doc(_uid).collection('favorites').get();
    setState(() {
      _favorites = snapshot.docs.map((doc) => {
        'id': doc.id,
        'title': doc['title'],
        'description': doc['description'],
      }).toList();
    });
  }

Future<void> _loadNutritionSummary() async {
  final snapshot = await _firestore.collection('users').doc(_uid).collection('diets').get();
  setState(() {
    for (final doc in snapshot.docs) {
      final parts = doc.id.split('-');
      final day = DateTime.utc(
        int.parse(parts[0]),
        int.parse(parts[1]),
        int.parse(parts[2]),
      );
      _nutritionSummary[day] = doc['nutrition'] ?? '';
      _dietData[day] = {
        '아침': List<String>.from(doc['아침'] ?? []),
        '점심': List<String>.from(doc['점심'] ?? []),
        '저녁': List<String>.from(doc['저녁'] ?? []),
      };
      if (doc.data().containsKey('goals')) {
        _goalsData[day] = Map<String, dynamic>.from(doc['goals']);
      }
    }
  });
}

Future<void> _loadFridgeIngredients() async {
  final snapshot = await _firestore.collection('users').doc(_uid).collection('ingredients').get();
  setState(() {
    _fridgeIngredients = snapshot.docs
        .map((doc) => doc['name'] as String)
        .toList();
  });
}

// 최근 3일 부족 영양소 추출
String get _threeDayLackingNutrition {
  final List<String> allSummaries = [];
  for (int i = 0; i < 3; i++) {
    final day = DateTime.now().subtract(Duration(days: i));
    final key = DateTime.utc(day.year, day.month, day.day);
    final summary = _nutritionSummary[key] ?? '';
    if (summary.isNotEmpty) allSummaries.add(summary);
  }
  return allSummaries.join(', ');
}

List<Map<String, dynamic>> get _recentDiets {
  final List<Map<String, dynamic>> result = [];
  for (int i = 0; i < 3; i++) {
    final day = DateTime.now().subtract(Duration(days: i));
    final key = DateTime.utc(day.year, day.month, day.day);
    final diet = _dietData[key];
    if (diet != null) {
      final allItems = [
        ...diet['아침'] ?? [],
        ...diet['점심'] ?? [],
        ...diet['저녁'] ?? [],
      ];
      if (allItems.isNotEmpty) {
        result.add({
          'date': '${day.month}월 ${day.day}일',
          'meals': allItems,
        });
      }
    }
  }
  return result;
}

  Future<void> _addFavorite(Map<String, dynamic> recipe) async {
    final doc = await _firestore.collection('users').doc(_uid).collection('favorites').add({
      'title': recipe['title'],
      'description': recipe['description'],
      'createdAt': FieldValue.serverTimestamp(),
    });
    setState(() {
      _favorites.add({
        'id': doc.id,
        'title': recipe['title'],
        'description': recipe['description'],
      });
    });
  }

  Future<void> _removeFavorite(String id) async {
    await _firestore.collection('users').doc(_uid).collection('favorites').doc(id).delete();
    setState(() {
      _favorites.removeWhere((item) => item['id'] == id);
    });
  }

  Future<void> _addToCalendar(String recipeName, String mealTime) async {
    final today = DateTime.now();
    final docId =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    final dayKey = DateTime.utc(today.year, today.month, today.day);
    final targetMeal = mealTime.isNotEmpty ? mealTime : '저녁';

    try {
      final doc = await _firestore.collection('users').doc(_uid).collection('diets').doc(docId).get();
      final data = doc.exists ? doc.data()! : <String, dynamic>{};

      Map<String, List<String>> currentDiet = {
        '아침': List<String>.from(data['아침'] ?? []),
        '점심': List<String>.from(data['점심'] ?? []),
        '저녁': List<String>.from(data['저녁'] ?? []),
      };
      currentDiet[targetMeal]!.add(recipeName);

      String summary = data['nutrition'] ?? '';
      Map<String, dynamic> nutrients =
          data.containsKey('nutrients') ? Map<String, dynamic>.from(data['nutrients']) : {};
      Map<String, dynamic> goals =
          data.containsKey('goals') ? Map<String, dynamic>.from(data['goals']) : {};

      try {
        final result = await GptService.analyzeNutrition(
          diet: currentDiet,
          age: _profile['age']?.toString(),
          gender: _profile['gender']?.toString(),
          previousNutrients: nutrients.isNotEmpty ? nutrients : null,
          previousDiet: currentDiet,
        );
        summary = result['summary'] ?? summary;
        nutrients = Map<String, dynamic>.from(result['nutrients'] ?? nutrients);
        goals = Map<String, dynamic>.from(result['goals'] ?? goals);
      } catch (e) {
        debugPrint('영양소 분석 실패 (기존 값 유지): $e');
      }

      await _firestore.collection('users').doc(_uid).collection('diets').doc(docId).set({
        '아침': currentDiet['아침'],
        '점심': currentDiet['점심'],
        '저녁': currentDiet['저녁'],
        'nutrition': summary,
        'nutrients': nutrients,
        'goals': goals,
        'advice': '',
        'updatedAt': FieldValue.serverTimestamp(),
      });

      setState(() {
        _nutritionSummary[dayKey] = summary;
        _dietData[dayKey] = currentDiet;
        if (goals.isNotEmpty) _goalsData[dayKey] = goals;
        _calendarRefreshTrigger++;
      });

    } catch (e) {
      debugPrint('캘린더 저장 실패: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('캘린더 저장에 실패했어요. 다시 시도해줘요.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> screens = [
      HomeScreen(
        goalsData: _goalsData,
        onProfileSaved: (profile) {
          setState(() {
            _profile = profile;
          });
        },
      ),
      CalendarScreen(
        onGoalsUpdated: (day, goals) {
          setState(() {
            _goalsData[day] = goals;
          });
        },
        profile: _profile,
        refreshTrigger: _calendarRefreshTrigger,
      ),
      FridgeScreen(),
      RecipeScreen(
        onAddFavorite: _addFavorite,
        onAddToCalendar: _addToCalendar,
        lackingNutrition: _threeDayLackingNutrition,
        fridgeIngredients: _fridgeIngredients,
        recentDiets: _recentDiets,
        profile: _profile, 
      ),
      FavoritesScreen(
        favorites: _favorites,
        onRemoveFavorite: _removeFavorite,
        onAddToCalendar: _addToCalendar,
      ),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: screens,
      ),
      bottomNavigationBar: SizedBox(
        height: 65,  
        child: BottomNavigationBar(
          type: BottomNavigationBarType.fixed,
          currentIndex: _selectedIndex,
          onTap: (index) => setState(() => _selectedIndex = index),
          items: const [
            BottomNavigationBarItem(icon: Icon(Icons.home), label: '홈'),
            BottomNavigationBarItem(icon: Icon(Icons.calendar_month), label: '캘린더'),
            BottomNavigationBarItem(icon: Icon(Icons.kitchen), label: '냉장고'),
            BottomNavigationBarItem(icon: Icon(Icons.restaurant_menu), label: '레시피 추천'),
            BottomNavigationBarItem(icon: Icon(Icons.star), label: '즐겨찾기'),
          ],
        ),
      ),
    );
  }
}