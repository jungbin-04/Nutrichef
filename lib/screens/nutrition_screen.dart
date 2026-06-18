import 'package:flutter/material.dart';
import '../services/gpt_service.dart';

class NutritionScreen extends StatefulWidget {
  final DateTime selectedDay;
  final Map<DateTime, Map<String, List<String>>> dietData;
  final Map<DateTime, Map<String, dynamic>> nutrientsData;
  final Map<DateTime, String> adviceData;
  final Map<DateTime, String> dietAnalysisData;
  final Function(DateTime, String) onSaveAdvice;
  final Function(DateTime, String) onSaveDietAnalysis;
  final Map<String, dynamic>? profile;

  const NutritionScreen({
    super.key,
    required this.selectedDay,
    required this.dietData,
    required this.nutrientsData,
    required this.adviceData,
    required this.dietAnalysisData,
    required this.onSaveAdvice,
    required this.onSaveDietAnalysis,
    this.profile,
  });

  @override
  State<NutritionScreen> createState() => _NutritionScreenState();
}

class _NutritionScreenState extends State<NutritionScreen> {
  static const List<String> _nutrientOrder = [
    '탄수화물', '단백질', '지방',
    '나트륨', '당류', '식이섬유',
    '칼슘', '철분', '비타민C', '칼륨',
  ];

  bool _isLoading = false;
  bool _isAnalysisLoading = false;
  String _gptAdvice = '';
  String _dietAnalysis = '';

  @override
  void initState() {
    super.initState();
    _loadGptAdvice();
    _loadDietAnalysis();
  }

  Map<String, double> _getSelectedDayNutrition() {
    final key = DateTime.utc(
      widget.selectedDay.year,
      widget.selectedDay.month,
      widget.selectedDay.day,
    );
    final nutrients = widget.nutrientsData[key];
    if (nutrients == null || nutrients.isEmpty) return {};
    final raw = nutrients.map((k, v) => MapEntry(k, (v as num).toDouble()));
    final sorted = <String, double>{};
    for (final k in _nutrientOrder) {
      if (raw.containsKey(k)) sorted[k] = raw[k]!;
    }
    return sorted;
  }

  Map<String, double> _getThreeDayAvgNutrition() {
    final Map<String, List<double>> allValues = {};
    for (int i = 0; i < 3; i++) {
      final day = widget.selectedDay.subtract(Duration(days: i));
      final key = DateTime.utc(day.year, day.month, day.day);
      final nutrients = widget.nutrientsData[key];
      if (nutrients != null && nutrients.isNotEmpty) {
        for (final entry in nutrients.entries) {
          allValues.putIfAbsent(entry.key, () => [])
              .add((entry.value as num).toDouble());
        }
      }
    }
    if (allValues.isEmpty) return {};
    final raw = allValues.map((k, v) =>
        MapEntry(k, v.reduce((a, b) => a + b) / v.length));
    final sorted = <String, double>{};
    for (final k in _nutrientOrder) {
      if (raw.containsKey(k)) sorted[k] = raw[k]!;
    }
    return sorted;
  }

  Future<void> _loadGptAdvice() async {
    final key = DateTime.utc(
      widget.selectedDay.year,
      widget.selectedDay.month,
      widget.selectedDay.day,
    );
    final cached = widget.adviceData[key] ?? '';
    if (cached.isNotEmpty) {
      setState(() => _gptAdvice = cached);
      return;
    }
    final diet = widget.dietData[key] ?? {};
    if (diet.isEmpty) return;

    setState(() => _isLoading = true);
    try {
      final advice = await GptService.getNutritionAdvice(
        diet: diet,
        name: widget.profile?['name'] as String?,
      );
      setState(() {
        _gptAdvice = advice;
        _isLoading = false;
      });
      widget.onSaveAdvice(widget.selectedDay, advice);
    } catch (e) {
      setState(() {
        _gptAdvice = '영양 데이터 로드 실패. 재시도 요망.';
        _isLoading = false;
      });
    }
  }

  Future<void> _loadDietAnalysis() async {
    final key = DateTime.utc(
      widget.selectedDay.year,
      widget.selectedDay.month,
      widget.selectedDay.day,
    );
    final cached = widget.dietAnalysisData[key] ?? '';
    if (cached.isNotEmpty) {
      setState(() => _dietAnalysis = cached);
      return;
    }
    final diet = widget.dietData[key] ?? {};
    final nutrients = widget.nutrientsData[key] ?? {};
    if (diet.isEmpty || nutrients.isEmpty) return;

    setState(() => _isAnalysisLoading = true);
    try {
      final analysis = await GptService.getDietAnalysis(
        diet: diet,
        nutrients: nutrients,
        name: widget.profile?['name'] as String?,
      );
      setState(() {
        _dietAnalysis = analysis;
        _isAnalysisLoading = false;
      });
      widget.onSaveDietAnalysis(widget.selectedDay, analysis);
    } catch (e) {
      setState(() {
        _dietAnalysis = '분석 데이터 로드 실패.';
        _isAnalysisLoading = false;
      });
    }
  }

  String _cleanAdvice(String raw) {
    return raw
        .replaceAll(RegExp(r'\*+'), '')
        .replaceAll(RegExp(r'^#+\s*', multiLine: true), '')
        .trim();
  }

  Color _barColor(double percent) {
    if (percent < 60) return Colors.grey;
    if (percent > 100) return const Color.fromARGB(255, 180, 73, 69);
    return const Color.fromARGB(255, 137, 176, 109);
  }

  Widget _buildBarChart(Map<String, double> data, String title) {
    if (data.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          const SizedBox(height: 16),
          const Text('식단 데이터 미입력.',
              style: TextStyle(color: Colors.grey, fontSize: 13)),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
        const SizedBox(height: 8),
        ...data.entries.map((entry) {
          final percent = entry.value.clamp(0.0, 150.0);
          final color = _barColor(entry.value);
          final label = entry.value < 60
              ? '⚠️ 부족'
              : entry.value > 100
                  ? '🔴 과잉'
                  : '✅ 적정';
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(entry.key, style: const TextStyle(fontSize: 13)),
                    Text(
                      '${entry.value.toStringAsFixed(0)}%  $label',
                      style: TextStyle(fontSize: 12, color: color),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Stack(
                  children: [
                    Container(
                      height: 10,
                      decoration: BoxDecoration(
                        color: Colors.grey[200],
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                    FractionallySizedBox(
                      widthFactor: (percent / 150).clamp(0.0, 1.0),
                      child: Container(
                        height: 10,
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                    ),
                    FractionallySizedBox(
                      widthFactor: 100 / 150,
                      child: Container(
                        height: 10,
                        decoration: const BoxDecoration(
                          border: Border(
                            right: BorderSide(color: Colors.black38, width: 2),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        }),
        const SizedBox(height: 4),
        Row(
          children: [
            Container(width: 2, height: 12, color: Colors.black38),
            const SizedBox(width: 4),
            const Text('권장량 기준선 (KDRIs)',
                style: TextStyle(fontSize: 11, color: Colors.black45)),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final selectedNutrition = _getSelectedDayNutrition();
    final threeDayNutrition = _getThreeDayAvgNutrition();

    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${widget.selectedDay.month}월 ${widget.selectedDay.day}일 영양 분석',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: const Color(0xFF4A5E2F),
        foregroundColor: Colors.white,
        toolbarHeight: 80,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 참고용 안내
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8E1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFD4A830)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline, size: 16, color: Color(0xFFD4A830)),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'AI 추정 기반 참고용 수치입니다.\n실제 섭취량과 다를 수 있어요.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF8B6914)),
                    ),
                  ),
                ],
              ),
            ),

            // 오늘 영양 섭취 차트
            Card(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: _buildBarChart(
                  selectedNutrition,
                  '${widget.selectedDay.month}월 ${widget.selectedDay.day}일 영양 섭취',
                ),
              ),
            ),
            const SizedBox(height: 16),

            // 최근 3일 평균 차트
            Card(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: _buildBarChart(
                  threeDayNutrition,
                  '최근 3일 평균 영양 섭취',
                ),
              ),
            ),
            const SizedBox(height: 16),

            // 뉴트리의 일일 식단 분석
            Card(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              color: Colors.yellow[50],
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Image.asset('assets/icons/Nutri.png',
                            width: 32, height: 32),
                        const SizedBox(width: 8),
                        const Text(
                          '뉴트리의 일일 식단 분석',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _isAnalysisLoading
                        ? const Center(
                            child: CircularProgressIndicator(
                                color: Color.fromARGB(255, 137, 176, 109)))
                        : Text(
                            _dietAnalysis.isEmpty
                                ? '식단 데이터 미입력 상태.\n식단 기록 후 분석 가능.'
                                : _cleanAdvice(_dietAnalysis),
                            style: const TextStyle(fontSize: 14, height: 1.6),
                          ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // 뉴트리의 영양 조언
            Card(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              color: Colors.green[50],
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Image.asset('assets/icons/Nutri.png',
                            width: 32, height: 32),
                        const SizedBox(width: 8),
                        const Text(
                          '뉴트리의 일일 영양 조언',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    _isLoading
                        ? const Center(
                            child: CircularProgressIndicator(
                                color: Color.fromARGB(255, 137, 176, 109)))
                        : Text(
                            _gptAdvice.isEmpty
                                ? '식단 데이터 미입력 상태.\n식단 기록 후 분석 가능.'
                                : _cleanAdvice(_gptAdvice),
                            style: const TextStyle(fontSize: 14, height: 1.6),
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