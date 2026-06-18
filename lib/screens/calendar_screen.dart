import 'package:flutter/material.dart';
import 'package:table_calendar/table_calendar.dart';
import '../services/gpt_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'nutrition_screen.dart';
import 'package:firebase_auth/firebase_auth.dart';

class CalendarScreen extends StatefulWidget {
  final Function(DateTime, Map<String, dynamic>)? onGoalsUpdated;
  final Map<String, dynamic>? profile;
  final int refreshTrigger;

  const CalendarScreen({
    super.key,
    this.onGoalsUpdated,
    this.profile,
    this.refreshTrigger = 0,
  });

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay;
  final Map<DateTime, Map<String, List<String>>> _dietData = {};
  final Map<DateTime, String> _nutritionSummary = {};
  final Map<DateTime, Map<String, dynamic>> _nutrientsData = {};
  final Map<DateTime, String> _adviceData = {};
  final Map<DateTime, Map<String, dynamic>> _goalsData = {};
  String get _uid => FirebaseAuth.instance.currentUser!.uid;
  final Map<DateTime, String> _dietAnalysisData = {};

  double _rowHeight = 75.0;
  double _dragStartY = 0.0;
  String _calendarMode = '혼합'; 

  @override
  void didUpdateWidget(CalendarScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshTrigger != oldWidget.refreshTrigger) {
      setState(() {
        _dietData.clear();
        _nutritionSummary.clear();
        _nutrientsData.clear();
        _adviceData.clear();
        _goalsData.clear();
      });
      _loadDietFromFirestore();
    }
  }

  @override
  void initState() {
    super.initState();
    _loadDietFromFirestore();
  }

  static const Map<String, Color> mealColors = {
    '아침': Color(0xFFC9A96E),
    '점심': Color(0xFF7A5C3A),
    '저녁': Color(0xFF3A5C3A),
  };

  Map<String, List<String>> _getDietForDay(DateTime day) {
    return _dietData[DateTime.utc(day.year, day.month, day.day)] ?? {};
  }

  void _updateDiet(DateTime day, Map<String, List<String>> newDiet) {
    setState(() {
      _dietData[DateTime.utc(day.year, day.month, day.day)] = newDiet;
    });
  }

  void _showCalendarModeDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('캘린더 보기 설정'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: ['혼합', '식단', '영양소'].map((mode) {
                  return RadioListTile<String>(
                    title: Text('${mode} 표기'),
                    value: mode,
                    groupValue: _calendarMode,
                    activeColor: Color.fromARGB(255, 137, 176, 109),
                    onChanged: (value) {
                      setDialogState(() {});
                      setState(() {
                        _calendarMode = value!;
                      });
                    },
                  );
                }).toList(),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('확인', style: TextStyle(color: Color.fromARGB(255, 137, 176, 109))),
                ),
              ],
            );
          },
        );
      },
    );
  }

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Future<void> _saveDietToFirestore(
      DateTime day, Map<String, List<String>> diet, String nutrition,
      Map<String, dynamic> nutrients, Map<String, dynamic> goals) async {
    final docId =
        '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
    await _firestore.collection('users').doc(_uid).collection('diets').doc(docId).set({
      '아침': diet['아침'] ?? [],
      '점심': diet['점심'] ?? [],
      '저녁': diet['저녁'] ?? [],
      'nutrition': nutrition,
      'nutrients': nutrients,
      'goals': goals,
      'advice': '',
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> _loadDietFromFirestore() async {
    final snapshot = await _firestore.collection('users').doc(_uid).collection('diets').get();
    setState(() {
      for (final doc in snapshot.docs) {
        final parts = doc.id.split('-');
        final day = DateTime.utc(
          int.parse(parts[0]),
          int.parse(parts[1]),
          int.parse(parts[2]),
        );
        _dietData[day] = {
          '아침': List<String>.from(doc['아침'] ?? []),
          '점심': List<String>.from(doc['점심'] ?? []),
          '저녁': List<String>.from(doc['저녁'] ?? []),
        };
        _nutritionSummary[day] = doc['nutrition'] ?? '';
        _adviceData[day] = doc['advice'] ?? '';
        if (doc.data().containsKey('nutrients')) {
          _nutrientsData[day] = Map<String, dynamic>.from(doc['nutrients']);
        }
        if (doc.data().containsKey('goals')) {
          _goalsData[day] = Map<String, dynamic>.from(doc['goals']);
        }
        if (doc.data().containsKey('dietAnalysis')) {
          _dietAnalysisData[day] = doc['dietAnalysis'] ?? '';
        }
      }
    });
  }

  Widget _buildDayCell(DateTime day, bool isToday, bool isSelected,
      {bool outside = false}) {
    final diet = _getDietForDay(day);
    final bool isLarge = _rowHeight > 54.0;
    final isWeekend =
        day.weekday == DateTime.saturday || day.weekday == DateTime.sunday;

    final textColor = outside
        ? Colors.grey[400]!
        : isWeekend
            ? Color.fromARGB(255, 180, 73, 69)
            : Colors.black87;

    return Container(
      decoration: isSelected
          ? BoxDecoration(
              border: Border.all(color: const Color(0xFF4A5E2F), width: 1.5),
              borderRadius: BorderRadius.circular(4),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 날짜 숫자 - 상단 중앙 고정
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: isToday
                ? Center(
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: const BoxDecoration(
                        color: const Color(0xFF3A3020),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Text(
                          '${day.day}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  )
                : Center(
                    child: Text(
                      '${day.day}',
                      style: TextStyle(
                        color: isSelected ? Colors.black : textColor,
                        fontSize: 13,
                        fontWeight: FontWeight.bold
                      ),
                    ),
                  ),
          ),

          // 식단 미리보기 (큰 뷰)
          if (isLarge) ...[
            const SizedBox(height: 2),
            // 식단만 뷰
            if (_calendarMode == '식단')
              for (final meal in ['아침', '점심', '저녁'])
                if ((diet[meal] ?? []).isNotEmpty)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
                    padding: const EdgeInsets.symmetric(vertical: 1),
                    decoration: BoxDecoration(
                      color: mealColors[meal],
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: Text(
                      diet[meal]![0],
                      style: const TextStyle(fontSize: 7, color: Colors.white),
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),

            // 영양소만 뷰
            if (_calendarMode == '영양소') ...[
              Builder(builder: (context) {
                final key = DateTime.utc(day.year, day.month, day.day);
                final nutrients = _nutrientsData[key];
                if (nutrients == null) return const SizedBox.shrink(); 
                final entries = [
                  {'label': '탄수화물', 'key': '탄수화물'},
                  {'label': '단백질', 'key': '단백질'},
                  {'label': '지방', 'key': '지방'},
                ];
                return Column(
                  children: entries.map((e) {
                    final value = nutrients != null
                        ? (nutrients[e['key']] as num?)?.toDouble()
                        : null;
                    final color = value == null
                        ? Colors.grey[300]!
                        : value < 60
                            ? Colors.grey
                            : value > 100
                                ? Color.fromARGB(255, 180, 73, 69)
                                : Color.fromARGB(255, 137, 176, 109);
                    return Container(
                      width: double.infinity,
                      margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
                      padding: const EdgeInsets.symmetric(vertical: 1),
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: Text(
                        e['label']!,
                        style: const TextStyle(fontSize: 7, color: Colors.white),
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                    );
                  }).toList(),
                );
              }),
            ],

            // 혼합 뷰
            if (_calendarMode == '혼합') ...[
              const SizedBox(height: 2),
              // 식단 동그라미 줄
              if (['아침', '점심', '저녁'].any((m) => (diet[m] ?? []).isNotEmpty))
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: ['아침', '점심', '저녁'].map((meal) {
                    final hasMeal = (diet[meal] ?? []).isNotEmpty;
                    return Container(
                      width: 8,
                      height: 8,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(
                        color: hasMeal ? mealColors[meal] : Colors.grey[300],
                        shape: BoxShape.circle,
                      ),
                    );
                  }).toList(),
                ),
              const SizedBox(height: 2),
              // 영양소 동그라미 줄
              Builder(builder: (context) {
                final key = DateTime.utc(day.year, day.month, day.day);
                final nutrients = _nutrientsData[key];
                if (nutrients == null) return const SizedBox.shrink(); 
                return Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: ['탄수화물', '단백질', '지방'].map((k) {
                    final value = nutrients != null
                        ? (nutrients[k] as num?)?.toDouble()
                        : null;
                    final color = value == null
                        ? Colors.grey[300]!
                        : value < 60
                            ? Colors.grey
                            : value > 100
                                ? Color.fromARGB(255, 180, 73, 69)
                                : Color.fromARGB(255, 137, 176, 109);
                    return Container(
                      width: 8,
                      height: 8,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    );
                  }).toList(),
                );
              }),
            ],

          ] else ...[
            const SizedBox(height: 2),
            // 식단만 뷰
            if (_calendarMode == '식단')
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final meal in ['아침', '점심', '저녁'])
                    if ((diet[meal] ?? []).isNotEmpty)
                      Container(
                        width: 6,
                        height: 6,
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        decoration: BoxDecoration(
                          color: mealColors[meal],
                          shape: BoxShape.circle,
                        ),
                      ),
                ],
              ),

            // 영양소만 뷰
            if (_calendarMode == '영양소')
              Builder(builder: (context) {
                final key = DateTime.utc(day.year, day.month, day.day);
                final nutrients = _nutrientsData[key];
                if (nutrients == null) return const SizedBox.shrink();
                return Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: ['탄수화물', '단백질', '지방'].map((k) {
                    final value = (nutrients[k] as num?)?.toDouble();
                    final color = value == null
                        ? Colors.grey[300]!
                        : value < 60
                            ? Colors.grey
                            : value > 100
                                ? Color.fromARGB(255, 180, 73, 69)
                                : Color.fromARGB(255, 137, 176, 109);
                    return Container(
                      width: 6,
                      height: 6,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    );
                  }).toList(),
                );
              }),

            // 혼합 뷰
            if (_calendarMode == '혼합')
              Builder(builder: (context) {
                final key = DateTime.utc(day.year, day.month, day.day);
                final nutrients = _nutrientsData[key];
                final hasDiet = ['아침', '점심', '저녁'].any((m) => (diet[m] ?? []).isNotEmpty);
                if (!hasDiet && nutrients == null) return const SizedBox.shrink();
                return Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // 식단 동그라미 3개
                    ...['아침', '점심', '저녁'].map((meal) {
                      final hasMeal = (diet[meal] ?? []).isNotEmpty;
                      return Container(
                        width: 5,
                        height: 5,
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        decoration: BoxDecoration(
                          color: hasMeal ? mealColors[meal] : Colors.grey[300],
                          shape: BoxShape.circle,
                        ),
                      );
                    }),
                    const SizedBox(width: 4),
                    // 영양소 동그라미 3개
                    ...['탄수화물', '단백질', '지방'].map((k) {
                      final value = nutrients != null
                          ? (nutrients[k] as num?)?.toDouble()
                          : null;
                      final color = value == null
                          ? Colors.grey[300]!
                          : value < 60
                              ? Colors.grey
                              : value > 100
                                  ? Color.fromARGB(255, 180, 73, 69)
                                  : Color.fromARGB(255, 137, 176, 109);
                      return Container(
                        width: 5,
                        height: 5,
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                        ),
                      );
                    }),
                  ],
                );
              }),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF4A5E2F),
        toolbarHeight: 80,
        title: const Column(
          children: [
            Text(
              '캘린더',
              style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.settings, color: Colors.white),
            onPressed: _showCalendarModeDialog,
          ),
        ],
      ),
      body: GestureDetector(
        onVerticalDragStart: (details) {
          _dragStartY = details.globalPosition.dy;
        },
        onVerticalDragUpdate: (details) {
          final diff = details.globalPosition.dy - _dragStartY;
          setState(() {
            _rowHeight = (_rowHeight + diff * 0.3).clamp(38.0, 75.0);
            _dragStartY = details.globalPosition.dy;
          });
        },
        onVerticalDragEnd: (details) {
          setState(() {
            _rowHeight = _rowHeight > 64.0 ? 75.0 : 38.0;
          });
        },
        child: Column(
          children: [
            TableCalendar(
              daysOfWeekHeight: 30,
              firstDay: DateTime.utc(2020, 1, 1),
              lastDay: DateTime.utc(2030, 12, 31),
              focusedDay: _focusedDay,
              selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
              locale: 'ko_KR',
              rowHeight: _rowHeight,
              availableCalendarFormats: const {
                CalendarFormat.month: '월간',
              },
              headerStyle: const HeaderStyle(
                formatButtonVisible: false,
                titleCentered: true,
                titleTextStyle: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              daysOfWeekStyle: const DaysOfWeekStyle(
                weekdayStyle: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold),
                weekendStyle: TextStyle(color: Color.fromARGB(255, 180, 73, 69), fontWeight: FontWeight.bold),
              ),
              
              onDaySelected: (selectedDay, focusedDay) {
                if (isSameDay(_selectedDay, selectedDay)) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => DietRecordScreen(
                        selectedDay: selectedDay,
                        initialDiet: _getDietForDay(selectedDay),
                        initialNutrients: _nutrientsData[DateTime.utc(
                          selectedDay.year,
                          selectedDay.month,
                          selectedDay.day,
                        )],
                        profile: widget.profile,
                        onSave: (updatedDiet, nutritionSummary, nutrients, goals) {
                          _updateDiet(selectedDay, updatedDiet);
                          setState(() {
                            _nutritionSummary[DateTime.utc(
                              selectedDay.year,
                              selectedDay.month,
                              selectedDay.day,
                            )] = nutritionSummary;
                            _nutrientsData[DateTime.utc(
                              selectedDay.year,
                              selectedDay.month,
                              selectedDay.day,
                            )] = nutrients;
                            _goalsData[DateTime.utc(
                              selectedDay.year,
                              selectedDay.month,
                              selectedDay.day,
                            )] = goals;
                            _adviceData[DateTime.utc(
                              selectedDay.year,
                              selectedDay.month,
                              selectedDay.day,
                            )] = '';
                          });
                          // main.dart 의 _goalsData 업데이트
                          widget.onGoalsUpdated?.call(
                            DateTime.utc(selectedDay.year, selectedDay.month, selectedDay.day),
                            goals,
                          );
                          _saveDietToFirestore(
                              selectedDay, updatedDiet, nutritionSummary, nutrients, goals);
                        },
                      ),
                    ),
                  );
                } else {
                  // 처음 탭하면 날짜만 선택
                  setState(() {
                    _selectedDay = selectedDay;
                    _focusedDay = focusedDay;
                  });
                }
              },
              calendarBuilders: CalendarBuilders(
                defaultBuilder: (context, day, focusedDay) =>
                    _buildDayCell(day, false, false),
                todayBuilder: (context, day, focusedDay) =>
                    _buildDayCell(day, true, false),
                selectedBuilder: (context, day, focusedDay) =>
                    _buildDayCell(day, false, true),
                outsideBuilder: (context, day, focusedDay) =>
                    _buildDayCell(day, false, false, outside: true),
                markerBuilder: (context, day, events) => null,
              ),
              calendarStyle: const CalendarStyle(
                todayDecoration: BoxDecoration(color: Colors.transparent),
                selectedDecoration: BoxDecoration(color: Colors.transparent),
                weekendTextStyle: TextStyle(color: Color.fromARGB(255, 180, 73, 69)),
                cellMargin: EdgeInsets.all(2),
                outsideDaysVisible: true,
              ),
            ),
            const SizedBox(height: 6),

            // 드래그 핸들
            Center(
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 6),
                width: 56,
                height: 6,
                decoration: BoxDecoration(
                  color: const Color(0xFF3A3020),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),

            const Divider(height: 1),

            // 영양소 요약
            GestureDetector(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => NutritionScreen(
                      selectedDay: _selectedDay ?? DateTime.now(),
                      dietData: _dietData,
                      nutrientsData: _nutrientsData,
                      adviceData: _adviceData,
                      dietAnalysisData: _dietAnalysisData, 
                      profile: widget.profile,
                      onSaveAdvice: (day, advice) async {
                        final docId =
                            '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
                        await _firestore.collection('users').doc(_uid).collection('diets').doc(docId).update({
                          'advice': advice,
                        });
                        setState(() {
                          _adviceData[DateTime.utc(day.year, day.month, day.day)] = advice;
                        });
                      },
                      onSaveDietAnalysis: (day, analysis) async { 
                        final docId =
                            '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
                        await _firestore.collection('users').doc(_uid).collection('diets').doc(docId).update({
                          'dietAnalysis': analysis,
                        });
                        setState(() {
                          _dietAnalysisData[DateTime.utc(day.year, day.month, day.day)] = analysis;
                        });
                      },
                    ),
                  ),
                );
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                color: const Color(0xFFD4A830),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${(_selectedDay ?? DateTime.now()).month}월 ${(_selectedDay ?? DateTime.now()).day}일 영양소 요약',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF3A3020),
                        fontSize: 13,
                      ),
                    ),
                    Expanded(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              _nutritionSummary[DateTime.utc(
                                    (_selectedDay ?? DateTime.now()).year,
                                    (_selectedDay ?? DateTime.now()).month,
                                    (_selectedDay ?? DateTime.now()).day,
                                  )] ??
                                  '식단 입력 후 분석',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                              ),
                              textAlign: TextAlign.right,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.chevron_right, color: Colors.white),
                  ],
                ),
              ),
            ),
            // 영양소 미니 차트
            if (_nutrientsData[DateTime.utc(
                  (_selectedDay ?? DateTime.now()).year,
                  (_selectedDay ?? DateTime.now()).month,
                  (_selectedDay ?? DateTime.now()).day,
                )] != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 8),
                    ...(() {
                      final key = DateTime.utc(
                        (_selectedDay ?? DateTime.now()).year,
                        (_selectedDay ?? DateTime.now()).month,
                        (_selectedDay ?? DateTime.now()).day,
                      );
                      final nutrients = _nutrientsData[key] ?? {};
                      final priorityKeys = ['탄수화물', '단백질', '지방', '나트륨', '당류', '식이섬유', '칼슘', '철분', '비타민C', '칼륨'];
                      final displayKeys = priorityKeys.where((k) => nutrients.containsKey(k)).toList();
                      final macros = displayKeys.where((k) => ['탄수화물', '단백질', '지방'].contains(k)).toList();
                      final others = displayKeys.where((k) => !['탄수화물', '단백질', '지방'].contains(k)).toList();

                      Widget buildBar(String k) {
                        final isMacro = ['탄수화물', '단백질', '지방'].contains(k);
                        final value = (nutrients[k] as num).toDouble().clamp(0.0, 150.0);
                        final Color barColor = value < 60
                            ? Colors.grey
                            : value > 100
                                ? Color.fromARGB(255, 180, 73, 69)
                                : Color.fromARGB(255, 137, 176, 109);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 48,
                                child: Text(
                                  k,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: isMacro ? FontWeight.bold : FontWeight.normal,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Stack(
                                  children: [
                                    Container(
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: Colors.grey[200],
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                    ),
                                    FractionallySizedBox(
                                      widthFactor: value / 150,
                                      child: Container(
                                        height: 8,
                                        decoration: BoxDecoration(
                                          color: barColor,
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 36,
                                child: Text(
                                  '${(nutrients[k] as num).toInt()}%',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: barColor,
                                    fontWeight: FontWeight.bold,
                                  ),
                                  textAlign: TextAlign.right,
                                ),
                              ),
                            ],
                          ),
                        );
                      }

                      return [
                        ...macros.map(buildBar),
                        const SizedBox(height: 15),
                        ...others.map(buildBar),
                      ];
                    })(),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class DietRecordScreen extends StatefulWidget {
  final DateTime selectedDay;
  final Map<String, List<String>> initialDiet;
  final Map<String, dynamic>? initialNutrients;
  final Function(Map<String, List<String>>, String, Map<String, dynamic>, Map<String, dynamic>) onSave;
  final Map<String, dynamic>? profile;
  
  const DietRecordScreen({
    super.key,
    required this.selectedDay,
    required this.initialDiet,
    this.initialNutrients,
    required this.onSave,
    this.profile,
  });

  @override
  State<DietRecordScreen> createState() => _DietRecordScreenState();
}

class _DietRecordScreenState extends State<DietRecordScreen> {
  late Map<String, List<String>> _dietMap;
  final Map<String, TextEditingController> _controllers = {
    '아침': TextEditingController(),
    '점심': TextEditingController(),
    '저녁': TextEditingController(),
  };
  bool _isLoading = false;
  String _nutritionSummary = '';

  @override
  void initState() {
    super.initState();
    _dietMap = {
      '아침': List.from(widget.initialDiet['아침'] ?? []),
      '점심': List.from(widget.initialDiet['점심'] ?? []),
      '저녁': List.from(widget.initialDiet['저녁'] ?? []),
    };
  }

  @override
  void dispose() {
    for (var c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _addItem(String mealTime) {
    final text = _controllers[mealTime]!.text.trim();
    if (text.isNotEmpty) {
      setState(() {
        _dietMap[mealTime]!.add(text);
        _controllers[mealTime]!.clear();
      });
    }
  }

Future<void> _save() async {
  final allEmpty = _dietMap.values.every((list) => list.isEmpty);
  if (allEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('식단 입력 요망')),
    );
    return;
  }

  setState(() => _isLoading = true);

  try {
    final result = await GptService.analyzeNutrition(
      diet: _dietMap,
      age: widget.profile?['age'],
      gender: widget.profile?['gender'],
      previousNutrients: widget.initialNutrients,
      previousDiet: widget.initialDiet,
    );
    final summary = result['summary'] ?? '';
    final nutrients = Map<String, dynamic>.from(result['nutrients'] ?? {});
    final goals = Map<String, dynamic>.from(result['goals'] ?? {});

    widget.onSave(_dietMap, summary, nutrients, goals);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('저장 완료: $summary')),
      );
      Navigator.pop(context);
    }
  } catch (e) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('영양소 분석 중 오류 발생.')),
      );
    }
  } finally {
    if (mounted) setState(() => _isLoading = false);
  }
}

  Widget _buildMealSection(String mealTime, IconData icon) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: Color.fromARGB(255, 137, 176, 109), size: 20),
                const SizedBox(width: 8),
                Text(
                  mealTime,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ..._dietMap[mealTime]!.map((item) => ListTile(
                  dense: true,
                  title: Text(item),
                  contentPadding: EdgeInsets.zero,
                  trailing: IconButton(
                    icon: const Icon(Icons.close,
                        size: 16, color: Colors.grey),
                    onPressed: () {
                      setState(() {
                        _dietMap[mealTime]!.remove(item);
                      });
                    },
                  ),
                )),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controllers[mealTime],
                    decoration: InputDecoration(
                      hintText: '$mealTime 메뉴 입력',
                      hintStyle: const TextStyle(fontSize: 13),
                      border: const OutlineInputBorder(),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    onSubmitted: (_) => _addItem(mealTime),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () => _addItem(mealTime),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF4A5E2F),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                  ),
                  child: const Text('추가'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${widget.selectedDay.month}월 ${widget.selectedDay.day}일 식단',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: const Color(0xFF4A5E2F),
        foregroundColor: Colors.white,
        toolbarHeight: 80,
        actions: [
          _isLoading
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  ),
                )
              : IconButton(
                onPressed: _save,
                icon: const Icon(Icons.check, color: Colors.white),
              ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFF5F5F5),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline, size: 14, color: Colors.grey),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '구체적 입력일수록 분석 정확도 상승.',
                      style: TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                  ),
                ],
              ),
            ),

            _buildMealSection('아침', Icons.wb_sunny_outlined),
            _buildMealSection('점심', Icons.wb_cloudy_outlined),
            _buildMealSection('저녁', Icons.nightlight_round),
          ],
        ),
      ),
    );
  }
}