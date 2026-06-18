import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/notification_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/gpt_service.dart';

class HomeScreen extends StatefulWidget {
  final Map<DateTime, Map<String, dynamic>> goalsData;
  final Function(Map<String, dynamic>) onProfileSaved;

  const HomeScreen({
    super.key,
    required this.goalsData,
    required this.onProfileSaved,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  String get _uid => FirebaseAuth.instance.currentUser!.uid;

  String _name = '';
  String _age = '';
  String _gender = '선택 안 함';
  String _allergies = '';

  int _level = 1;
  int _exp = 0;
  int _expToNextLevel = 100;

  Map<String, bool> _activeGoals = {
    '채소과일': true,
    '단백질식품': true,
    '유제품': true,
    '나트륨조절': true,
    '당류조절': true,
    '아침식사': true,
  };

  static const Map<String, String> goalLabels = {
    '채소과일': '🥦 채소·과일 매일 먹기',
    '단백질식품': '🥩 단백질 식품 매일 먹기',
    '유제품': '🥛 유제품 매일 먹기',
    '나트륨조절': '🧂 나트륨 150% 이하 유지',
    '당류조절': '🍫 당류 120% 이하 유지',
    '아침식사': '🍴 아침 챙겨 먹기',
  };

  static const Map<String, int> goalExp = {
    '채소과일': 20,
    '단백질식품': 10,
    '유제품': 10,
    '나트륨조절': 20,
    '당류조절': 10,
    '아침식사': 10,
  };

  bool _lunchAlarmOn = false;
  bool _dinnerAlarmOn = false;
  TimeOfDay _lunchAlarmTime = const TimeOfDay(hour: 10, minute: 0);
  TimeOfDay _dinnerAlarmTime = const TimeOfDay(hour: 17, minute: 0);

  bool _isEditing = false;
  bool _isLoading = true;

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _ageController = TextEditingController();
  final TextEditingController _allergiesController = TextEditingController();

  Map<String, dynamic> _localGoals = {};

  @override
  void initState() {
    super.initState();
    _syncLocalGoals();
    _loadProfile();
  }

  @override
  void didUpdateWidget(HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncLocalGoals();
  }

  void _syncLocalGoals() {
    final today = DateTime.utc(
      DateTime.now().year,
      DateTime.now().month,
      DateTime.now().day,
    );
    setState(() {
      _localGoals = Map<String, dynamic>.from(widget.goalsData[today] ?? {});
    });
  }

  Map<String, bool> get _todayGoals {
    return _localGoals.map((k, v) => MapEntry(k, v as bool));
  }

  int get _todayExp {
    final goals = _todayGoals;
    int exp = 0;
    for (final key in _activeGoals.keys) {
      if (_activeGoals[key] == true && goals[key] == true) {
        exp += goalExp[key] ?? 0;
      }
    }
    final allAchieved = _activeGoals.keys
        .where((k) => _activeGoals[k] == true)
        .every((k) => goals[k] == true);
    if (allAchieved && _activeGoals.values.any((v) => v)) exp += 20;
    return exp;
  }

  Future<void> _loadProfile() async {
    final doc = await _firestore.collection('users').doc(_uid).collection('profile').doc('user').get();
    if (doc.exists) {
      setState(() {
        _name = doc['name'] ?? '';
        _age = doc['age'] ?? '';
        _gender = doc['gender'] ?? '선택 안 함';
        _allergies = doc['allergies'] ?? '';
        _level = doc['level'] ?? 1;
        _exp = doc['exp'] ?? 0;
        _activeGoals = Map<String, bool>.from(
            doc['activeGoals'] ?? _activeGoals);
        _nameController.text = _name;
        _ageController.text = _age;
        _allergiesController.text = _allergies;
        _lunchAlarmOn = doc.data()!.containsKey('lunchAlarmOn')
            ? doc['lunchAlarmOn']
            : false;
        _dinnerAlarmOn = doc.data()!.containsKey('dinnerAlarmOn')
            ? doc['dinnerAlarmOn']
            : false;
        if (doc.data()!.containsKey('lunchAlarmHour')) {
          _lunchAlarmTime = TimeOfDay(
            hour: doc['lunchAlarmHour'],
            minute: doc['lunchAlarmMinute'] ?? 0,
          );
        }
        if (doc.data()!.containsKey('dinnerAlarmHour')) {
          _dinnerAlarmTime = TimeOfDay(
            hour: doc['dinnerAlarmHour'],
            minute: doc['dinnerAlarmMinute'] ?? 0,
          );
        }
      });

      widget.onProfileSaved({
        'name': _name,
        'age': _age,
        'gender': _gender,
        'allergies': _allergies,
        'activeGoals': _activeGoals,
      });
    }
    setState(() => _isLoading = false);
    _syncLocalGoals();
    await _checkAndSettleExp();
  }

  Future<void> _checkAndSettleExp() async {
    final profileRef = _firestore
        .collection('users').doc(_uid).collection('profile').doc('user');
    final doc = await profileRef.get();
    if (!doc.exists) return;

    final lastSettledDate = doc.data()?.containsKey('lastSettledDate') == true
        ? doc['lastSettledDate'] as String
        : '';

    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    final yesterdayStr =
        '${yesterday.year}-${yesterday.month.toString().padLeft(2, '0')}-${yesterday.day.toString().padLeft(2, '0')}';

    if (lastSettledDate.isEmpty) {
      await profileRef.update({'lastSettledDate': yesterdayStr});
      return;
    }
    if (lastSettledDate == yesterdayStr) return;

    final lastSettled = DateTime.parse(lastSettledDate);
    if (!lastSettled.isBefore(yesterday)) return;

    // ★ widget.goalsData 대신 Firestore에서 직접 식단 문서를 읽어 정산
    final dietsSnap = await _firestore
        .collection('users').doc(_uid).collection('diets').get();
    final Map<String, Map<String, dynamic>> goalsByDate = {};
    for (final d in dietsSnap.docs) {
      if (d.data().containsKey('goals')) {
        goalsByDate[d.id] = Map<String, dynamic>.from(d['goals']);
      }
    }

    int totalEarnedExp = 0;
    int newExp = doc['exp'] ?? 0;
    int newLevel = doc['level'] ?? 1;
    final activeGoals = Map<String, bool>.from(doc['activeGoals'] ?? _activeGoals);

    DateTime current = lastSettled.add(const Duration(days: 1));
    while (!current.isAfter(yesterday)) {
      final dateStr =
          '${current.year}-${current.month.toString().padLeft(2, '0')}-${current.day.toString().padLeft(2, '0')}';
      final dayGoals = goalsByDate[dateStr] ?? {};

      if (dayGoals.isNotEmpty) {
        int earnedExp = 0;
        for (final k in activeGoals.keys) {
          if (activeGoals[k] == true && dayGoals[k] == true) {
            earnedExp += goalExp[k] ?? 0;
          }
        }
        final allAchieved = activeGoals.keys
            .where((k) => activeGoals[k] == true)
            .every((k) => dayGoals[k] == true);
        if (allAchieved && activeGoals.values.any((v) => v)) earnedExp += 20;

        totalEarnedExp += earnedExp;
        newExp += earnedExp;
        while (newExp >= 100) {
          newExp -= 100;
          newLevel++;
        }
      }
      current = current.add(const Duration(days: 1));
    }

    await profileRef.update({
      'exp': newExp,
      'level': newLevel,
      'lastSettledDate': yesterdayStr,
    });

    setState(() {
      _exp = newExp;
      _level = newLevel;
    });

    if (totalEarnedExp == 0) return;
    if (mounted) {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('경험치 정산 완료.'),
          content: Text(
            '목표 달성 보상 지급.\n+$totalEarnedExp EXP 주입 완료.\n\nLv.$newLevel | $newExp / 100 EXP',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('확인'),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _saveProfile() async {
    setState(() {
      _name = _nameController.text.trim();
      _age = _ageController.text.trim();
      _allergies = _allergiesController.text.trim();
      _isEditing = false;
    });

    await _firestore.collection('users').doc(_uid).collection('profile').doc('user').set({
      'name': _name,
      'age': _age,
      'gender': _gender,
      'allergies': _allergies,
      'level': _level,
      'exp': _exp,
      'activeGoals': _activeGoals,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    widget.onProfileSaved({
      'name': _name,
      'age': _age,
      'gender': _gender,
      'allergies': _allergies,
      'activeGoals': _activeGoals,
    });
  }

  Future<void> _saveAlarmSettings() async {
    await _firestore.collection('users').doc(_uid).collection('profile').doc('user').update({
      'lunchAlarmOn': _lunchAlarmOn,
      'dinnerAlarmOn': _dinnerAlarmOn,
      'lunchAlarmHour': _lunchAlarmTime.hour,
      'lunchAlarmMinute': _lunchAlarmTime.minute,
      'dinnerAlarmHour': _dinnerAlarmTime.hour,
      'dinnerAlarmMinute': _dinnerAlarmTime.minute,
    });

    // 냉장고 재료 가져오기
    final snapshot = await _firestore
        .collection('users').doc(_uid).collection('ingredients').get();
    final ingredients = snapshot.docs.map((doc) => doc['name'] as String).toList();

    // GPT로 알림 내용 생성
    String notificationBody = '오늘은 뭘 먹을지 뉴트리가 추천해준다.';
    try {
      final suggestion = await GptService.getSuggestedRecipeForNotification(
        ingredients: ingredients,
      );
      notificationBody = '오늘의 추천: $suggestion';
    } catch (e) {
      // 실패 시 기본 문구 사용
    }

    if (_lunchAlarmOn) {
      await NotificationService.scheduleMealNotification(
        id: NotificationService.lunchNotificationId,
        title: '뉴트리의 점심 추천',
        body: notificationBody,
        hour: _lunchAlarmTime.hour,
        minute: _lunchAlarmTime.minute,
      );
    } else {
      await NotificationService.cancelNotification(
          NotificationService.lunchNotificationId);
    }

    if (_dinnerAlarmOn) {
      await NotificationService.scheduleMealNotification(
        id: NotificationService.dinnerNotificationId,
        title: '뉴트리의 저녁 추천',
        body: notificationBody,
        hour: _dinnerAlarmTime.hour,
        minute: _dinnerAlarmTime.minute,
      );
    } else {
      await NotificationService.cancelNotification(
          NotificationService.dinnerNotificationId);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _ageController.dispose();
    _allergiesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF4A5E2F),
        toolbarHeight: 80,
        title: const Text(
          '홈',
          style: TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: Icon(
              _isEditing ? Icons.check : Icons.edit,
              color: Colors.white,
            ),
            onPressed: () {
              if (_isEditing) {
                _saveProfile();
              } else {
                setState(() => _isEditing = true);
              }
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [

            // 프로필 카드
            if (_isEditing ||
                (_name.isEmpty &&
                    _age.isEmpty &&
                    _gender == '선택 안 함' &&
                    _allergies.isEmpty))
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.person, color: Color(0xFF4A5E2F)),
                          SizedBox(width: 8),
                          Text('프로필',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 16)),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (!_isEditing)
                        Text(
                          '프로필 데이터 미입력 상태.\n편집 모드에서 입력 요망.',
                          style:
                              TextStyle(color: Colors.grey[400], fontSize: 13),
                        )
                      else ...[
                        TextField(
                          controller: _nameController,
                          decoration: const InputDecoration(
                            labelText: '이름',
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _ageController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: '나이',
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                          ),
                        ),
                        const SizedBox(height: 8),
                        DropdownButtonFormField<String>(
                          value: _gender,
                          isDense: true,
                          decoration: const InputDecoration(
                            labelText: '성별',
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                          ),
                          items: ['선택 안 함', '남성', '여성']
                              .map((g) =>
                                  DropdownMenuItem(value: g, child: Text(g)))
                              .toList(),
                          onChanged: (val) => setState(() => _gender = val!),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _allergiesController,
                          decoration: const InputDecoration(
                            labelText: '못 먹는 것',
                            hintText: '예: 땅콩, 갑각류...',
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

            const SizedBox(height: 8),

            // 레벨/경험치 카드
            if (!_isEditing)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Image.asset('assets/icons/Nutri.png', width: 37, height: 37),
                            const SizedBox(width: 8),
                            Text(
                              'Lv.$_level',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 20,
                                color: Color(0xFF3A3020),
                              ),
                            ),
                            if (_name.isNotEmpty) ...[
                              const SizedBox(width: 8),
                              Text(
                                _name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 20,
                                  color: Color(0xFF3A3020),
                                ),
                              ),
                            ],
                          ],
                        ),
                        Text(
                          '$_exp / $_expToNextLevel EXP',
                          style: const TextStyle(
                            color: Color(0xFF3A3020),
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: _exp / _expToNextLevel,
                        minHeight: 14,
                        backgroundColor: const Color(0xFFE0D4A0),
                        valueColor: const AlwaysStoppedAnimation<Color>(
                            Color(0xFFD4A830)),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '오늘 획득 가능 경험치: +$_todayExp',
                      style: const TextStyle(
                        color: Color(0xFFD4A830),
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 8),

            // 오늘의 목표 카드
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.flag, color: Color(0xFF4A5E2F)),
                            SizedBox(width: 8),
                            Text('오늘의 목표',
                                style: TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 16)),
                          ],
                        ),
                        if (_isEditing)
                          Text('목표 설정',
                              style: TextStyle(
                                  color: Colors.grey[500], fontSize: 12)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ...goalLabels.entries
                        .where((entry) =>
                            _isEditing || (_activeGoals[entry.key] ?? true))
                        .map((entry) {
                      final key = entry.key;
                      final label = entry.value;
                      final isActive = _activeGoals[key] ?? true;
                      final isAchieved = _todayGoals[key] ?? false;
                      final exp = goalExp[key] ?? 0;

                      return Padding(
                        padding: EdgeInsets.symmetric(vertical: _isEditing ? 0 : 2),
                        child: Row(
                          children: [
                            GestureDetector(
                              onTap: _isEditing
                                  ? () async {
                                      final today = DateTime.utc(
                                        DateTime.now().year,
                                        DateTime.now().month,
                                        DateTime.now().day,
                                      );
                                      final todayStr =
                                          '${DateTime.now().year}-${DateTime.now().month.toString().padLeft(2, '0')}-${DateTime.now().day.toString().padLeft(2, '0')}';
                                      final updatedGoals =
                                          Map<String, dynamic>.from(
                                              _localGoals);
                                      updatedGoals[key] = !isAchieved;
                                      await _firestore
                                        .collection('users').doc(_uid).collection('diets')
                                        .doc(todayStr)
                                        .set(
                                          {'goals': updatedGoals},
                                          SetOptions(merge: true),
                                        );
                                      setState(() {
                                        _localGoals = updatedGoals;
                                        widget.goalsData[today] = updatedGoals;
                                      });
                                    }
                                  : null,
                              child: Icon(
                                isAchieved
                                    ? Icons.check_circle
                                    : Icons.radio_button_unchecked,
                                color: isAchieved
                                    ? const Color(0xFF4A5E2F)
                                    : Colors.grey[400],
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                label,
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                            Text(
                              '+${exp}EXP',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFFD4A830),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (_isEditing)
                            SizedBox(
                              height: 30,
                              child: FittedBox(
                                fit: BoxFit.contain,
                                child: Switch(
                                  value: isActive,
                                  activeColor: const Color(0xFF4A5E2F),
                                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  onChanged: (val) {
                                    setState(() {
                                      _activeGoals[key] = val;
                                    });
                                  },
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                    const SizedBox(height: 12),
                    const Divider(thickness: 1.5),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: const [
                        Text('전부 달성 보너스',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 13)),
                        Text('+20EXP',
                            style: TextStyle(
                                color: Color(0xFFD4A830),
                                fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 8),

            // 알림 설정 카드 (편집 모드에서만)
            if (_isEditing)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.notifications_outlined,
                              color: Color(0xFF4A5E2F)),
                          SizedBox(width: 8),
                          Text('식사 알림',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 16)),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          const Text('점심 알림',
                              style: TextStyle(fontSize: 14)),
                          const Spacer(),
                          if (_lunchAlarmOn)
                            GestureDetector(
                              onTap: () async {
                                final picked = await showTimePicker(
                                  context: context,
                                  initialTime: _lunchAlarmTime,
                                );
                                if (picked != null) {
                                  setState(() => _lunchAlarmTime = picked);
                                  await _saveAlarmSettings();
                                }
                              },
                              child: Text(
                                _lunchAlarmTime.format(context),
                                style: const TextStyle(
                                    color: Color(0xFF4A5E2F),
                                    fontWeight: FontWeight.bold),
                              ),
                            ),
                          const SizedBox(width: 8),
                          Switch(
                            value: _lunchAlarmOn,
                            activeColor: const Color(0xFF4A5E2F),
                            onChanged: (val) async {
                              setState(() => _lunchAlarmOn = val);
                              await _saveAlarmSettings();
                            },
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          const Text('저녁 알림',
                              style: TextStyle(fontSize: 14)),
                          const Spacer(),
                          if (_dinnerAlarmOn)
                            GestureDetector(
                              onTap: () async {
                                final picked = await showTimePicker(
                                  context: context,
                                  initialTime: _dinnerAlarmTime,
                                );
                                if (picked != null) {
                                  setState(() => _dinnerAlarmTime = picked);
                                  await _saveAlarmSettings();
                                }
                              },
                              child: Text(
                                _dinnerAlarmTime.format(context),
                                style: const TextStyle(
                                    color: Color(0xFF4A5E2F),
                                    fontWeight: FontWeight.bold),
                              ),
                            ),
                          const SizedBox(width: 8),
                          Switch(
                            value: _dinnerAlarmOn,
                            activeColor: const Color(0xFF4A5E2F),
                            onChanged: (val) async {
                              setState(() => _dinnerAlarmOn = val);
                              await _saveAlarmSettings();
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}