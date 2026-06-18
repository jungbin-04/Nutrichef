import 'package:flutter/material.dart';
import '../services/gpt_service.dart';
import 'dart:convert';
import 'package:flutter/services.dart';

class RecipeScreen extends StatefulWidget {
  final Function(Map<String, dynamic>)? onAddFavorite;
  final Function(String, String)? onAddToCalendar;
  final String? lackingNutrition;
  final List<String>? fridgeIngredients;
  final List<Map<String, dynamic>>? recentDiets;
  final Map<String, dynamic>? profile;

  const RecipeScreen({
    super.key,
    this.onAddFavorite,
    this.onAddToCalendar,
    this.lackingNutrition,
    this.fridgeIngredients,
    this.recentDiets,
    this.profile,
  });

  @override
  State<RecipeScreen> createState() => _RecipeScreenState();
}

class _RecipeScreenState extends State<RecipeScreen> {
  final Map<String, bool> _genres = {
    '한식': true,
    '양식': true,
    '중식': true,
    '일식': true,
  };

  String _difficulty = '무관';
  String _mealTime = '';
  bool _fridgeOnly = false;
  List<Map<String, dynamic>> _allIngredients = [];

  final TextEditingController _requiredIngredientController = TextEditingController();
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final List<Map<String, dynamic>> _messages = [];
  List<String> _quickReplies = [];
  List<String> _selectedGenres = [];
  String _extraRequest = '';
  String _lastRecommendedMenus = '';

  bool _started = false;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadAllIngredients();
  }

  Future<void> _loadAllIngredients() async {
    final String data = await rootBundle.loadString('assets/ingredients.json');
    final List<dynamic> jsonList = jsonDecode(data);
    setState(() {
      _allIngredients = jsonList.map((e) => {
        'name': e['name'],
        'category': e['category'],
      }).toList();
    });
  }

  Future<void> _startRecommendation() async {
    final selectedGenres =
        _genres.entries.where((e) => e.value).map((e) => e.key).toList();
    if (selectedGenres.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('카테고리를 하나 이상 선택할 것.')),
      );
      return;
    }
    if (_mealTime.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('끼니를 선택할 것.')),
      );
      return;
    }

    _selectedGenres = selectedGenres;

    // 필수 사용 재료 검증
    final requiredText = _requiredIngredientController.text.trim();
    String requiredIngredientPrompt = '';
    if (requiredText.isNotEmpty) {
      final inputItems = requiredText.split(',').map((e) => e.trim()).toList();
      final unknownItems = inputItems.where((item) =>
          widget.fridgeIngredients?.any((f) => f.contains(item)) != true &&
          !_allIngredients.any((a) => a['name'] == item)).toList();

      if (unknownItems.isNotEmpty) {
        final confirm = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('재료 확인'),
            content: Text(
              '${unknownItems.join(', ')}은(는) 음식 재료가 아닐 수 있음.\n그래도 계속하나?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('취소', style: TextStyle(color: Colors.grey)),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('계속', style: TextStyle(color: Color(0xFF4A5E2F))),
              ),
            ],
          ),
        );
        if (confirm != true) return;
      }
      requiredIngredientPrompt = '필수 사용 재료: $requiredText';
    }

    _extraRequest = [
      if (_inputController.text.trim().isNotEmpty) _inputController.text.trim(),
      if (requiredText.isNotEmpty) requiredIngredientPrompt,
      if (_difficulty != '무관') '조리 난이도: $_difficulty',
      if (_mealTime.isNotEmpty) '끼니: $_mealTime',
      if (_fridgeOnly) '냉장고 재료만 사용',
    ].join(', ');

    final userMessage = [
      selectedGenres.join(', '),
      if (_mealTime.isNotEmpty) _mealTime,
      if (_difficulty != '무관') _difficulty,
      if (_fridgeOnly) '냉장고 재료만',
      if (_inputController.text.trim().isNotEmpty) _inputController.text.trim(),
    ].join(' · ');

    setState(() {
      _started = true;
      _messages.clear();
      _messages.add({'role': 'user', 'text': userMessage});
      _isLoading = true;
      _quickReplies = [];
      _inputController.clear();
    });

    _scrollToBottom();

    try {
      final result = await GptService.recommendRecipe(
        genres: selectedGenres,
        extraRequest: _extraRequest,
        ingredients: widget.fridgeIngredients ?? [],
        recentDiets: widget.recentDiets ?? [],
        lackingNutrition: widget.lackingNutrition ?? '',
        profile: widget.profile,
        previousMenus: '',
        fridgeOnly: _fridgeOnly,
      );

      setState(() {
        _isLoading = false;
        _messages.add({'role': 'assistant', 'text': result});
        final menuCount = RegExp(r'^\d+\.', multiLine: true)
            .allMatches(result)
            .length
            .clamp(1, 3);
        _quickReplies = [
          for (int i = 1; i <= menuCount; i++) '$i번 레시피',
          '재추천',
        ];
      });
      _lastRecommendedMenus = result;
    } catch (e) {
      setState(() {
        _isLoading = false;
        _messages.add({
          'role': 'assistant',
          'text': '추천 데이터 처리 중 오류 발생. 재시도 요망.'
        });
      });
    }

    _scrollToBottom();
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _reset() {
    setState(() {
      _started = false;
      _messages.clear();
      _quickReplies = [];
      _inputController.clear();
      _requiredIngredientController.clear();
      _genres.updateAll((key, value) => true);
      _difficulty = '무관';
      _mealTime = '';
      _fridgeOnly = false;
    });
  }

  Future<void> _sendMessage(String text) async {
    if (text.trim().isEmpty) return;

    setState(() {
      _messages.add({'role': 'user', 'text': text});
      _isLoading = true;
      _quickReplies = [];
      _inputController.clear();
    });

    _scrollToBottom();

    try {
      if (text == '재추천') {
        final result = await GptService.recommendRecipe(
          genres: _selectedGenres,
          extraRequest: _extraRequest,
          ingredients: widget.fridgeIngredients ?? [],
          recentDiets: widget.recentDiets ?? [],
          lackingNutrition: widget.lackingNutrition ?? '',
          profile: widget.profile,
          previousMenus: _lastRecommendedMenus,
        );
        setState(() {
          _isLoading = false;
          _messages.add({'role': 'assistant', 'text': result});
          final menuCount = RegExp(r'^\d+\.', multiLine: true)
              .allMatches(result)
              .length
              .clamp(1, 3);
          _quickReplies = [
            for (int i = 1; i <= menuCount; i++) '$i번 레시피',
            '재추천',
          ];
        });
        _lastRecommendedMenus = result;
      } else if (text.contains('번 레시피')) {
        final lastRecommend = _messages.lastWhere(
          (m) => m['role'] == 'assistant' && m['text'].contains('[추천 메뉴]'),
          orElse: () => {'text': ''},
        );
        final num = text.replaceAll(RegExp(r'[^0-9]'), '');
        final recommendText = lastRecommend['text'] as String;
        final lines = recommendText.split('\n');

        String stripMd(String s) => s.replaceAll('*', '').replaceAll('#', '').trim();

        final menuLine = lines.firstWhere(
          (l) => RegExp('^\\s*#*\\s*\\**\\s*$num\\.').hasMatch(l),
          orElse: () => '$num. 레시피',
        );
        final menuName = stripMd(menuLine)
            .replaceFirst(RegExp(r'^\d+\.\s*'), '')
            .trim();

        List<String> purchaseNeeded = [];
        final menuLineIndex = lines.indexOf(menuLine);
        if (menuLineIndex != -1) {
          for (int i = menuLineIndex + 1;
              i < lines.length && i < menuLineIndex + 5;
              i++) {
            final line = lines[i].trim();
            if (line.startsWith('- 구매 필요:') ||
                line.startsWith('- **구매 필요**:') ||
                line.startsWith('구매 필요:')) {
              final purchasePart = line
                  .replaceFirst(RegExp(r'^-?\s*\*?\*?구매 필요\*?\*?:\s*'), '')
                  .trim();
              if (purchasePart != '없음') {
                purchaseNeeded =
                    purchasePart.split(',').map((e) => e.trim()).toList();
              }
              break;
            }
            if (RegExp(r'^\d+\.').hasMatch(line)) break;
          }
        }

        List<String> allIngredients = [];
        if (menuLineIndex != -1) {
          for (int i = menuLineIndex + 1;
              i < lines.length && i < menuLineIndex + 5;
              i++) {
            final line = lines[i].trim();
            if (line.startsWith('- 재료:') ||
                line.startsWith('- **재료**:') ||
                line.startsWith('재료:')) {
              final ingredientPart = line
                  .replaceFirst(RegExp(r'^-?\s*\*?\*?재료\*?\*?:\s*'), '')
                  .trim();
              allIngredients =
                  ingredientPart.split(',').map((e) => e.trim()).toList();
              break;
            }
            if (RegExp(r'^\d+\.').hasMatch(line)) break;
          }
        }

        final recipeData = await GptService.getRecipeDetail(
          menuName: menuName,
          fridgeIngredients: widget.fridgeIngredients ?? [],
          purchaseNeeded: purchaseNeeded,
          allIngredients: allIngredients,
        );

        final title = recipeData['title'] ?? menuName;
        final ingredients = recipeData['ingredients'] ?? '';
        final steps = recipeData['steps'] ?? '';
        final nutritionPoint = recipeData['nutrition_point'] ?? '';

        final formattedText = '''[$title]

재료: $ingredients

조리 순서:
$steps

영양 포인트: $nutritionPoint''';

        setState(() {
          _isLoading = false;
          _messages.add({'role': 'assistant', 'text': formattedText});
          _quickReplies = ['캘린더에 기록', '즐겨찾기에 저장', '둘 다 저장'];
        });
      } else if (['캘린더에 기록', '즐겨찾기에 저장', '둘 다 저장'].contains(text)) {
        final lastRecipe = _messages.lastWhere(
          (m) => m['role'] == 'assistant' && m['text'].contains('재료:'),
          orElse: () => {'text': ''},
        );
        if (lastRecipe['text'].isNotEmpty) {
          final titleMatch =
              RegExp(r'\[(.+?)\]').firstMatch(lastRecipe['text'] as String);
          final title = titleMatch?.group(1)?.trim() ?? '레시피';
          if (text == '즐겨찾기에 저장' || text == '둘 다 저장') {
            widget.onAddFavorite?.call({
              'title': title,
              'description': lastRecipe['text'],
            });
          }
          if (text == '캘린더에 기록' || text == '둘 다 저장') {
            widget.onAddToCalendar?.call(title, _mealTime);
          }
        }
        setState(() {
          _isLoading = false;
          _messages.add({'role': 'assistant', 'text': '$text 완료.'});
          _quickReplies = [];
        });
      } else {
        final intent = await GptService.judgeIntent(userMessage: text);

        if (intent == 'recipe') {
          final result = await GptService.recommendRecipe(
            genres: _selectedGenres,
            extraRequest: '$_extraRequest / $text',
            ingredients: widget.fridgeIngredients ?? [],
            recentDiets: widget.recentDiets ?? [],
            lackingNutrition: widget.lackingNutrition ?? '',
            profile: widget.profile,
            previousMenus: _lastRecommendedMenus,
            fridgeOnly: _fridgeOnly,
          );
          setState(() {
            _isLoading = false;
            _messages.add({'role': 'assistant', 'text': result});
            final menuCount = RegExp(r'^\d+\.', multiLine: true)
                .allMatches(result)
                .length
                .clamp(1, 3);
            _quickReplies = [
              for (int i = 1; i <= menuCount; i++) '$i번 레시피',
              '재추천',
            ];
          });
          _lastRecommendedMenus = result;
        } else if (intent == 'food_question') {
          final answer = await GptService.answerFoodQuestion(
            question: text,
            name: widget.profile?['name'] as String?,
          );
          setState(() {
            _isLoading = false;
            _messages.add({'role': 'assistant', 'text': answer});
            final prevCount = RegExp(r'^\d+\.', multiLine: true)
                .allMatches(_lastRecommendedMenus)
                .length
                .clamp(1, 3);
            _quickReplies = [
              for (int i = 1; i <= prevCount; i++) '$i번 레시피',
              '재추천',
            ];
          });
        } else {
          setState(() {
            _isLoading = false;
            _messages.add({
              'role': 'assistant',
              'text': '뉴트리는 레시피 추천 및 식품 관련 질의만 처리 가능하다. 다른 메뉴 추천이 필요하면 입력할 것.',
            });
            final prevCount = RegExp(r'^\d+\.', multiLine: true)
                .allMatches(_lastRecommendedMenus)
                .length
                .clamp(1, 3);
            _quickReplies = [
              for (int i = 1; i <= prevCount; i++) '$i번 레시피',
              '재추천',
            ];
          });
        }
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
        _messages.add({'role': 'assistant', 'text': '오류 발생. 재시도 요망.'});
      });
    }

    _scrollToBottom();
  }

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    _requiredIngredientController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF4A5E2F),
        toolbarHeight: 80,
        title: const Text(
          '레시피 추천',
          style: TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
        actions: [
          if (_started)
            TextButton(
              onPressed: _reset,
              child: const Text(
                '처음으로',
                style: TextStyle(color: Colors.white),
              ),
            ),
        ],
      ),
      body: _started ? _buildChatView() : _buildStartView(),
    );
  }

  Widget _buildStartView() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '뉴트리의 기호도 조사',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 20),

         Row(
            children: [
              const Text('카테고리 선택',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              const Text(' *',
                  style: TextStyle(
                    color: Color(0xFF3A3020),
                    fontWeight: FontWeight.bold,
                    fontFamily: '',
                    fontSize: 14,
                  )),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: _genres.keys.map((genre) {
              final selected = _genres[genre]!;
              return GestureDetector(
                onTap: () => setState(() => _genres[genre] = !selected),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: selected
                        ? const Color(0xFF3A3020)
                        : const Color.fromARGB(255, 190, 190, 182),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: selected
                          ? const Color(0xFF3A3020)
                          : const Color.fromARGB(255, 190, 190, 182),
                    ),
                  ),
                  child: Text(
                    genre,
                    style: TextStyle(
                      color: selected ? Colors.white : const Color(0xFF4A4033),
                      fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 20),

          const Text('요청 사항', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          TextField(
            controller: _inputController,
            decoration: InputDecoration(
              hintText: '알러지, 다이어트, 비건 등...',
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFF3A3020), width: 2),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFF3A3020), width: 2),
              ),
              filled: true,
              fillColor: const Color(0xFFFAF7EE),
            ),
          ),
          const SizedBox(height: 20),

          const Text('필수 사용 재료', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          TextField(
            controller: _requiredIngredientController,
            decoration: InputDecoration(
              hintText: '복수 입력 시 쉼표(,)로 구분',
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFF3A3020), width: 2),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFF3A3020), width: 2),
              ),
              filled: true,
              fillColor: const Color(0xFFFAF7EE),
            ),
          ),
          const SizedBox(height: 20),

          Row(
            children: [
              const Text('조리 난이도',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              const Text(' *',
                  style: TextStyle(
                    color: Color(0xFF3A3020),
                    fontWeight: FontWeight.bold,
                    fontFamily: '',
                    fontSize: 14,
                  )),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: ['간단', '적당', '무관'].map((level) {
              return Expanded(
                child: RadioListTile<String>(
                  title: Text(level, style: const TextStyle(fontSize: 13)),
                  value: level,
                  groupValue: _difficulty,
                  activeColor: const Color(0xFF4A5E2F),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  onChanged: (val) => setState(() => _difficulty = val!),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 8),

          Row(
            children: [
              const Text('끼니 선택',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              const Text(' *',
                  style: TextStyle(
                    color: Color(0xFF3A3020),
                    fontWeight: FontWeight.bold,
                    fontFamily: '',
                    fontSize: 14,
                  )),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: ['아침', '점심', '저녁'].map((meal) {
              return Expanded(
                child: RadioListTile<String>(
                  title: Text(meal, style: const TextStyle(fontSize: 13)),
                  value: meal,
                  groupValue: _mealTime,
                  activeColor: const Color(0xFF4A5E2F),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  onChanged: (val) => setState(() => _mealTime = val!),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 8),

          CheckboxListTile(
            title: const Text('냉장고에 있는 재료만 사용'),
            value: _fridgeOnly,
            activeColor: const Color(0xFF4A5E2F),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            onChanged: (val) => setState(() => _fridgeOnly = val!),
          ),
          const SizedBox(height: 24),

          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _startRecommendation,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF3A3020),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                '추천 받기',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChatView() {
    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.all(16),
            itemCount: _messages.length + (_isLoading ? 1 : 0),
            itemBuilder: (context, index) {
              if (index == _messages.length) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      const SizedBox(width: 12),
                      const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFF4A5E2F),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text('생각 중...',
                          style: TextStyle(color: Color(0xFF8A7A4A))),
                    ],
                  ),
                );
              }

              final msg = _messages[index];
              final isUser = msg['role'] == 'user';

              if (isUser) {
                return Align(
                  alignment: Alignment.centerRight,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.of(context).size.width * 0.75,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF4A5E2F),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      msg['text'],
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ),
                );
              } else {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipOval(
                        child: Image.asset(
                          'assets/icons/Nutri0.png',
                          width: 36,
                          height: 36,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '뉴트리',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF3A3020),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 10),
                            constraints: BoxConstraints(
                              maxWidth: MediaQuery.of(context).size.width * 0.65,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFAF5E4),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: const Color(0xFFDDD8C4)),
                            ),
                            child: Text(
                              msg['text'],
                              style: const TextStyle(
                                color: Color(0xFF3A3020),
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }
            },
          ),
        ),

        if (_quickReplies.isNotEmpty)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          color: const Color(0xFFF0E8CC),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _quickReplies.map((reply) {
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: GestureDetector(
                    onTap: () => _sendMessage(reply),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        border: Border.all(color: const Color(0xFF4A5E2F)),
                        borderRadius: BorderRadius.circular(20),
                        color: const Color(0xFFFAF5E4),
                      ),
                      child: Text(
                        reply,
                        style: const TextStyle(
                            color: Color(0xFF4A5E2F), fontSize: 13),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),

        Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          decoration: const BoxDecoration(
            color: Color(0xFFFAF5E4),
            border: Border(top: BorderSide(color: Color(0xFFDDD8C4))),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _inputController,
                  decoration: const InputDecoration(
                    hintText: '추가 요청 사항 입력 가능',
                    border: InputBorder.none,
                  ),
                  onSubmitted: _sendMessage,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.send, color: Color(0xFF4A5E2F)),
                onPressed: () => _sendMessage(_inputController.text),
              ),
            ],
          ),
        ),
      ],
    );
  }
}