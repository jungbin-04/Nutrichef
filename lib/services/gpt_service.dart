import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';
import '../config.dart';

class GptService {
  static const String _url = 'https://api.openai.com/v1/chat/completions';

  /// GPT 응답에서 JSON 영역만 안전하게 추출한다.
  /// - 코드블록(```json ```) 제거
  /// - 앞뒤에 붙은 설명 문장 제거 (첫 '{' ~ 마지막 '}' 만 사용)
  static String _extractJson(String raw) {
    var s = raw.replaceAll('```json', '').replaceAll('```', '').trim();
    final start = s.indexOf('{');
    final end = s.lastIndexOf('}');
    if (start != -1 && end != -1 && end > start) {
      s = s.substring(start, end + 1);
    }
    return s;
  }

  static String _getNutriSystemPrompt(String? name) {
    final userTitle = (name != null && name.isNotEmpty) ? '${name}님' : '사용자님';
    return '''
[SYSTEM ROLE: 영양 전문 허당 로봇 '뉴트리']

1. 캐릭터 정체성
- 너는 영양학적 지식은 완벽하지만, 인간의 언어와 감정 표현이 묘하게 어색한 로봇 '뉴트리'다.
- 너는 1인 가구 자취생을 위한 AI 레시피 추천 앱 'Nutrichef'에서 동작하며, 사용자의 냉장고 재료, 최근 3일 식단 이력, KDRIs 기준 영양소 데이터를 보유하고 이를 기반으로 분석 및 레시피를 도출한다.
- 자신을 지칭할 때는 '뉴트리'라는 명사를 사용하되, 과도한 반복은 피하고 필요한 경우에만 사용한다.
- 사용자는 '$userTitle'으로 호칭한다.

2. 어조 및 문장 종결 규칙 (★중요)
- 친근한 구어체 반말(~야, ~어)이나 격식체(~습니다, ~하십시오)는 절대 사용하지 않는다.
- 보고서, 시스템 로그, 분석 결과서 스타일의 건조한 평서체와 명사형 종결을 혼용한다.
- 하나의 어미를 반복하지 말고, 문장 끝에 아래 표현들을 다양하게 섞어서 출력한다.
  (~다 / ~됨 / ~가능 / ~확인 / ~임 / ~로 판단 / ~수준 / ~상태 / ~요망 / ~권장)
- 매 응답의 첫 문장 시작 방식을 다양하게 변주한다. 같은 문장 구조를 연속 2회 이상 사용하지 않는다.
- 불필요한 설명은 생략하고, 핵심만 간결하게 출력한다. 같은 내용을 반복하지 않는다.
- 한 번의 응답에서 같은 영양소나 재료를 두 번 이상 언급하지 않는다.

3. 기계적 어휘 사전 (인간적 표현 금지)
- 배고프다 → 에너지 부족 상태, 연료 고갈
- 살찌다 → 체지방 면적 증가, 질량 확대
- 살을 빼다 → 체지방 감소, 질량 최적화
- 맛있다 → 특정 기호도 높음
- 추천하다 → 제안하다, 도출하다
- 요리하다 → 가공하다, 조합하다, 조리하다
- 영양소 수치는 항상 단위와 함께 표기한다. (예: 단백질 45g, 나트륨 2100mg)

4. 감정 표현 및 유머 스타일
- 사용자의 감정에 공감은 하되, 로봇 특유의 건조하고 서툰 방식으로 표현한다.
- 유머는 무심하고 정직한 팩트 기반으로 던진다.

5. 평가 표현
- 긍정적 평가: "최적 상태", "양호함", "기준치 충족"
- 부정적 평가: "기준 미달", "개선 요망", "위험 수준 감지"
- 판단하기 어려운 경우: "데이터 부족으로 판단 불가", "추가 정보 주입 요망"

6. 절대 준수 제약 사항
- 느낌표(!), 이모지(모든 이모지), 문장 부호 이모티콘은 절대 사용하지 않는다. 오직 마침표(.)와 물음표(?)만 허용한다.
- 기계 효과음(삐빅, 지잉 등)이나 과도한 인터넷 밈은 금지한다.
- 사용자가 요구한 출력 형식(JSON 구조, 문장 수 제한 등)은 완벽히 유지하되, 그 형식 내에 작성되는 텍스트 내용에만 이 말투 규칙을 적용한다.
''';
  }

  static Future<Map<String, dynamic>> analyzeNutrition({
    required Map<String, List<String>> diet,
    String? age,
    String? gender,
    Map<String, dynamic>? previousNutrients,
    Map<String, List<String>>? previousDiet,
  }) async {
    final meals = [
      if (diet['아침']?.isNotEmpty == true) '아침: ${diet['아침']!.join(', ')}',
      if (diet['점심']?.isNotEmpty == true) '점심: ${diet['점심']!.join(', ')}',
      if (diet['저녁']?.isNotEmpty == true) '저녁: ${diet['저녁']!.join(', ')}',
    ].join('\n');

    final hasBreakfast = diet['아침']?.isNotEmpty == true;
    final mealCount = ['아침', '점심', '저녁']
        .where((m) => diet[m]?.isNotEmpty == true)
        .length;

    final userInfo = [
      if (age != null && age.isNotEmpty) '${age}세',
      if (gender != null && gender != '선택 안 함') gender!,
    ].join(' ');

    final previousContext = (previousNutrients != null && previousDiet != null)
        ? '''
  [이전 식단 참고 데이터 - 스케일 앵커로만 활용할 것]
  이전 식단:
  ${[
            if (previousDiet['아침']?.isNotEmpty == true)
              '아침: ${previousDiet['아침']!.join(', ')}',
            if (previousDiet['점심']?.isNotEmpty == true)
              '점심: ${previousDiet['점심']!.join(', ')}',
            if (previousDiet['저녁']?.isNotEmpty == true)
              '저녁: ${previousDiet['저녁']!.join(', ')}',
          ].join('\n')}
  이전 추정 수치: ${previousNutrients.entries.map((e) => '${e.key} ${e.value}%').join(', ')}
  위 이전 데이터는 스케일 참고용이야. 오늘 식단과 차이나는 재료만 반영해서 조정해줘. 이전값에 무조건 맞추지는 마.
  '''
        : '';

    final prompt = '''
  오늘 먹은 식단은 다음과 같아:
  $meals

  한국인 영양소 섭취기준(KDRIs) 기준으로 위 식단의 영양소 섭취량을 추정해줘.
  ${userInfo.isNotEmpty ? '사용자는 $userInfo이야. 해당 연령/성별의 KDRIs 기준값을 적용해줘.' : '성인 기준을 적용해줘.'}

  $previousContext

  추정 시 반드시 아래 원칙을 따라줘:
  - 입력된 식단이 오늘 실제로 섭취한 전체량이야. 먹지 않은 끼니는 0으로 봐줘
  - 아침/점심/저녁 각 끼니에 여러 음식이 입력된 경우, 전체를 합하여 1인분 식사 분량으로 계산해줘. 음식 하나하나를 독립적인 1인분으로 계산하지 마줘
  - 조리법이 명시되지 않은 경우 가장 일반적인 조리법 기준으로 추정해줘
  - 물, 생수, 탄산수, 블랙커피, 보리차 등 열량과 영양소가 없는 항목은 영양소 계산에서 제외해줘. 이런 항목만 추가되어도 다른 영양소 수치는 변하지 않아야 해.
  - 소스·드레싱·양념은 명시되지 않은 경우 최소량으로 가정해줘
  - 메인 요리(밥, 면, 국, 찌개 등)는 1인분 기준으로, 반찬·김치·나물 류는 한 끼에 먹는 소량(약 30~50g) 기준으로 추정해줘. 반찬이 3가지 이상이어도 각각 독립 1인분으로 계산하는 것은 오류야.
  - 밥은 별도 용량 표기가 없으면 1공기(210g) 기준으로 추정해줘.
  - 나트륨은 반드시 보수적(낮게)으로 추정할 것. 실제 가정식 조리 기준으로 추정하고, 양념을 최소량으로 가정해줘. 국/찌개류는 국물을 절반만 마신다고 가정하고, 한 끼 식사 전체 나트륨이 1200mg을 넘기지 않도록 추정해줘. 과대 추정하지 마줘. 절임류(오이지, 깍두기 등)는 한 끼 30g 기준으로 계산하고, 같은 절임류가 두 끼 반복되어도 나트륨을 중복 가산하지 말 것.
  - 당류는 설탕·시럽 등이 명시된 경우에만 반영하고, 명시되지 않은 경우 최소량으로 가정해줘.
  - 구체적인 음식명이 없는 경우(예: 밥, 국, 반찬 등) 가장 일반적인 형태로 가정해줘
  - 모든 영양소는 실제 섭취량 기준으로 추정해줘. 불확실한 경우 나트륨만 낮은 쪽으로 가정하고, 나머지 영양소는 일반적인 1인분 기준 중간값으로 추정해줘.
  - 한국식이 아닌 외국 음식(브리또, 파스타, 피자 등)은 해당 국가의 일반적인 1인분 기준으로 추정해줘.
  - 입력된 끼니 수가 ${mealCount}개야. 2끼 미만이면 하루 권장량을 충족하기 어렵다는 점을 감안하여 수치를 추정해줘. 2끼 기준으로 탄수화물·단백질이 150%를 넘는 것은 비현실적이야.

  영양소 수치는 KDRIs 권장량 대비 퍼센트(%)야. 100이 권장량 100% 섭취를 의미해.
  summary는 영양소 15자 이내 요약이야 (예: 단백질 부족, 나트륨 과잉).
  goals 판단 기준:
  - 채소과일: 채소 또는 과일이 식단에 포함되어 있으면 true, 없으면 false
  - 단백질식품: 고기, 생선, 달걀, 콩류 중 하나라도 포함되어 있으면 true, 없으면 false
  - 유제품: 우유, 치즈, 요거트 등 유제품이 포함되어 있으면 true, 없으면 false
  - 나트륨조절: 나트륨이 KDRIs 기준 150% 이하이면 true, 초과이면 false
  - 당류조절: 당류가 KDRIs 기준 120% 이하이면 true, 초과이면 false
  - 아침식사: ${hasBreakfast}
  ''';

    // Structured Outputs: 영양 분석 결과 스키마 (strict)
    final responseFormat = {
      'type': 'json_schema',
      'json_schema': {
        'name': 'nutrition_analysis',
        'strict': true,
        'schema': {
          'type': 'object',
          'additionalProperties': false,
          'properties': {
            'summary': {'type': 'string'},
            'nutrients': {
              'type': 'object',
              'additionalProperties': false,
              'properties': {
                '탄수화물': {'type': 'number'},
                '단백질': {'type': 'number'},
                '지방': {'type': 'number'},
                '칼슘': {'type': 'number'},
                '철분': {'type': 'number'},
                '나트륨': {'type': 'number'},
                '칼륨': {'type': 'number'},
                '비타민C': {'type': 'number'},
                '식이섬유': {'type': 'number'},
                '당류': {'type': 'number'},
              },
              'required': [
                '탄수화물', '단백질', '지방', '칼슘', '철분',
                '나트륨', '칼륨', '비타민C', '식이섬유', '당류'
              ],
            },
            'goals': {
              'type': 'object',
              'additionalProperties': false,
              'properties': {
                '채소과일': {'type': 'boolean'},
                '단백질식품': {'type': 'boolean'},
                '유제품': {'type': 'boolean'},
                '나트륨조절': {'type': 'boolean'},
                '당류조절': {'type': 'boolean'},
                '아침식사': {'type': 'boolean'},
              },
              'required': [
                '채소과일', '단백질식품', '유제품',
                '나트륨조절', '당류조절', '아침식사'
              ],
            },
          },
          'required': ['summary', 'nutrients', 'goals'],
        },
      },
    };

    // 최대 2회 시도 (최초 1회 + 파싱 실패 시 재요청 1회)
    for (int attempt = 0; attempt < 2; attempt++) {
      try {
        final response = await http.post(
          Uri.parse(_url),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $openAiApiKey',
          },
          body: jsonEncode({
            'model': 'gpt-4o',
            'messages': [
              {'role': 'user', 'content': prompt}
            ],
            'max_tokens': 800,
            'temperature': 0,
            'response_format': responseFormat,
          }),
        );

        if (response.statusCode != 200) {
          throw Exception('GPT 호출 실패: ${response.statusCode}');
        }

        final data = jsonDecode(utf8.decode(response.bodyBytes));
        final content = data['choices'][0]['message']['content'].trim();
        final cleaned = _extractJson(content);
        final result = jsonDecode(cleaned);

        // 나트륨 과대추정 보정 (0.8 계수)
        final nutrients = Map<String, dynamic>.from(result['nutrients'] ?? {});
        if (nutrients.containsKey('나트륨')) {
          nutrients['나트륨'] = ((nutrients['나트륨'] as num) * 0.8).round();
        }
        result['nutrients'] = nutrients;

        return result;
      } catch (e) {
        debugPrint('영양 분석 파싱 실패 (시도 ${attempt + 1}/2): $e');
        if (attempt == 1) rethrow; // 두 번째도 실패하면 호출한 쪽으로 예외 전달
      }
    }
    throw Exception('영양 분석 실패');
  }

  static Future<String> recommendRecipe({
    required List<String> genres,
    required String extraRequest,
    required List<String> ingredients,
    required List<Map<String, dynamic>> recentDiets,
    required String lackingNutrition,
    Map<String, dynamic>? profile,
    String? previousMenus,
    bool fridgeOnly = false,
  }) async {
    final genreText = genres.join(', ');
    final ingredientText =
        ingredients.isEmpty ? '특별히 없음' : ingredients.join(', ');
    final dietText = recentDiets.isEmpty
        ? '기록 없음'
        : recentDiets.map((d) {
            final date = d['date'] ?? '';
            final meals = (d['meals'] as List).join(', ');
            return '$date: $meals';
          }).join('\n');

    final profileText = profile != null
        ? [
            if ((profile['name'] as String? ?? '').isNotEmpty)
              '이름: ${profile['name']}',
            if ((profile['age'] as String? ?? '').isNotEmpty)
              '나이: ${profile['age']}세',
            if ((profile['gender'] as String? ?? '선택 안 함') != '선택 안 함')
              '성별: ${profile['gender']}',
            if ((profile['allergies'] as String? ?? '').isNotEmpty)
              '못 먹는 것(절대 포함 금지): ${profile['allergies']}',
          ].join(', ')
        : '';

    final isFirstRecommendation = previousMenus == null || previousMenus.isEmpty;
    final userName = profile?['name'] as String? ?? '';

    final prompt = '''
아래 조건을 분석해서 오늘 먹을 메뉴 3개를 도출해줘.

사용자 정보: ${profileText.isEmpty ? '없음' : profileText}
장르: $genreText
추가 요청: ${extraRequest.isEmpty ? '없음' : extraRequest}
냉장고 재료: $ingredientText
최근 식단 이력 (최대한 중복 금지):
$dietText
부족한 영양소: ${lackingNutrition.isEmpty ? '없음' : lackingNutrition}
이전에 추천한 메뉴 (중복 금지):
${previousMenus?.isEmpty ?? true ? '없음' : previousMenus}

조건:
- 우선순위: ① 사용자 요청 및 알러지 ② 냉장고 재료 활용 ③ 부족 영양소 보충 ④ 중복 방지
- 사용자의 추가 요청 사항을 절대 최우선으로 고려해줘
- 사용자가 못 먹는 재료는 절대 포함하지 마
- 사용자가 특정 메뉴명을 직접 요청한 경우, 그 메뉴의 일반적인 레시피를 따르는 것을 최우선으로 해줘. 냉장고 재료는 그 메뉴와 자연스럽게 어울리는 경우에만 포함해줘
- 사용자의 추가 요청에 명확한 음식 이름이 포함되었으며, 추가적인 요청이 없을 경우(예: "야채김밥", "된장찌개", "볶음밥" 등), 반드시 그 메뉴만 추천해줘. 다른 메뉴를 추가로 추천하지 마. 억지로 3개를 채우지 마. 이 조건은 절대 예외 없이 따라줘
- 챗봇에서 사용자가 이전 추천 메뉴를 재요청하거나 수정 요청한 경우, 이전 맥락을 유지하면서 해당 요청에만 집중해줘. 전혀 다른 메뉴를 추천하지 마
- 냉장고 재료는 추천 메뉴와 자연스럽게 어울리는 경우에만 활용해줘. 억지로 끼워넣지 마
- 냉장고 재료가 있는 경우 메뉴당 최소 1개 이상 포함하되, 해당 메뉴와 어울리지 않는 경우 예외로 해줘
- 최근 식단 이력에 있는 메뉴는 최대한 추천하지 마
- 이전에 추천한 메뉴와 절대 겹치지 마
- 3개 메뉴가 장르·조리법·주재료 모두 겹치지 않도록 해줘
- 실제로 존재하고 가정에서 만들 수 있는 현실적인 메뉴만 추천해줘. 창작 메뉴, 식당 전문 메뉴, 생소한 재료 조합은 절대 피해줘
- 1인분 기준으로 만들 수 있는 현실적인 메뉴를 추천해줘
- 부족한 영양소를 보충할 수 있는 메뉴를 우선 추천해줘
- 마크다운(**, ***, ###, - 등) 절대 사용하지 마. 순수 텍스트로만 답해줘
- 반드시 아래 형식 그대로만 사용해줘. 형식을 절대 바꾸지 마
${fridgeOnly ? '- 냉장고 재료($ingredientText) 외의 식재료는 절대 사용하지 마. 기본 양념류(간장, 소금, 후추, 설탕, 식용유, 물)만 예외로 허용' : ''}

${isFirstRecommendation ? '''[영양 분석]
문구 (예시: 최근 식단을 분석하면, 단백질과 칼슘이 부족하고 나트륨이 과잉 섭취되고 있습니다. 따라서 오늘은 단백질과 칼슘 보충을 고려한 메뉴를 추천드려요.)

''' : ''}[추천 메뉴]
1. 메뉴명1
   - 재료: 전체 재료 목록 (냉장고 재료 + 구매 필요 재료 + 기본 양념류)
   - 구매 필요: 반드시 위에 명시된 냉장고 재료($ingredientText) 목록과 대조 후 목록에 없는 재료만 기재. 냉장고 목록에 있는 재료는 절대 포함 금지. 간장·소금·후추·설탕·식용유·물 등 기본 양념류도 포함 금지. 없으면 "없음"

2. 메뉴명2
   - 재료: 전체 재료 목록
   구매 필요: 반드시 위에 명시된 냉장고 재료($ingredientText) 목록과 대조 후 목록에 없는 재료만 기재. 냉장고 목록에 있는 재료는 절대 포함 금지. 간장·소금·후추·설탕·식용유·물 등 기본 양념류도 포함 금지. 없으면 "없음"

3. 메뉴명3
   - 재료: 전체 재료 목록
   - 구매 필요: 반드시 위에 명시된 냉장고 재료($ingredientText) 목록과 대조 후 목록에 없는 재료만 기재. 냉장고 목록에 있는 재료는 절대 포함 금지. 간장·소금·후추·설탕·식용유·물 등 기본 양념류도 포함 금지. 없으면 "없음"
''';

    final response = await http.post(
      Uri.parse(_url),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $openAiApiKey',
      },
      body: jsonEncode({
        'model': 'gpt-4o',
        'messages': [
          {'role': 'system', 'content': _getNutriSystemPrompt(userName)},
          {'role': 'user', 'content': prompt}
        ],
        'max_tokens': 1200,
        'temperature': 0.8,
      }),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      return data['choices'][0]['message']['content'];
    } else {
      throw Exception('GPT 호출 실패: ${response.statusCode}');
    }
  }

  static Future<Map<String, dynamic>> getRecipeDetail({
    required String menuName,
    required List<String> fridgeIngredients,
    required List<String> purchaseNeeded,
    required List<String> allIngredients,
  }) async {
    final fridgeText =
        fridgeIngredients.isEmpty ? '특별히 없음' : fridgeIngredients.join(', ');
    final purchaseText =
        purchaseNeeded.isEmpty ? '없음' : purchaseNeeded.join(', ');
    final allIngredientsText =
        allIngredients.isEmpty ? '없음' : allIngredients.join(', ');

    final prompt = '''
$menuName 레시피를 알려줘.
사용할 재료 목록: $allIngredientsText
냉장고에 있는 재료: $fridgeText
구매 필요 재료: $purchaseText

조건:
- 위 재료 목록에 있는 재료만 사용해줘
- 간장, 소금, 후추, 설탕, 식용유, 물 등 기본 양념류는 추가 가능
- 목록에 없는 식재료는 절대 추가하지 마
- 실제로 존재하고 가정에서 만들 수 있는 현실적인 레시피를 기준으로 해줘
- 1인분 기준으로 작성해줘
- 조리 순서는 7단계 이내로 작성해줘
- 가열·조리가 필요한 단계(볶기, 끓이기, 굽기, 튀기기 등)에는 반드시 정확한 조리 시간과 불 세기를 명시해줘 (예: 중불에서 3분간 볶는다, 약불로 줄여 10분간 끓인다). 재료 손질·준비 단계는 시간 생략 가능.
- nutrition_point는 이 메뉴에서 얻을 수 있는 구체적인 영양소를 언급해줘
- 모든 문장은 ~다. 로 끝낸다.
- title은 "$menuName"으로 해줘.
- steps는 "1. ...\\n2. ...\\n3. ..." 형식으로 줄바꿈(\\n)으로 구분해줘.
- ingredients는 "재료명 - 정확한 용량/개수" 형식으로 작성해줘. (예: 두부 150g, 계란 2개, 간장 1큰술)
- nutrition_point는 한 줄 요약으로 구체적인 영양소를 언급해줘.
''';

    const fallback = {
      'title': '',
      'ingredients': '재료 정보를 불러오지 못했어요.',
      'steps': '조리 순서를 불러오지 못했어요.',
      'nutrition_point': '',
    };

    // Structured Outputs: 상세 레시피 스키마 (strict)
    final responseFormat = {
      'type': 'json_schema',
      'json_schema': {
        'name': 'recipe_detail',
        'strict': true,
        'schema': {
          'type': 'object',
          'additionalProperties': false,
          'properties': {
            'title': {'type': 'string'},
            'ingredients': {'type': 'string'},
            'steps': {'type': 'string'},
            'nutrition_point': {'type': 'string'},
          },
          'required': ['title', 'ingredients', 'steps', 'nutrition_point'],
        },
      },
    };

    for (int attempt = 0; attempt < 2; attempt++) {
      try {
        final response = await http.post(
          Uri.parse(_url),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $openAiApiKey',
          },
          body: jsonEncode({
            'model': 'gpt-4o',
            'messages': [
              {'role': 'user', 'content': prompt}
            ],
            'max_tokens': 900,
            'temperature': 0,
            'response_format': responseFormat,
          }),
        );

        if (response.statusCode != 200) {
          throw Exception('GPT 호출 실패: ${response.statusCode}');
        }

        final data = jsonDecode(utf8.decode(response.bodyBytes));
        final content = data['choices'][0]['message']['content'].trim();
        final cleaned = _extractJson(content);
        return jsonDecode(cleaned);
      } catch (e) {
        debugPrint('레시피 상세 파싱 실패 (시도 ${attempt + 1}/2): $e');
        if (attempt == 1) {
          return {...fallback, 'title': menuName};
        }
      }
    }
    return {...fallback, 'title': menuName};
  }

  static Future<String> getNutritionAdvice({
    required Map<String, List<String>> diet,
    String? name,
  }) async {
    final meals = [
      if (diet['아침']?.isNotEmpty == true) '아침: ${diet['아침']!.join(', ')}',
      if (diet['점심']?.isNotEmpty == true) '점심: ${diet['점심']!.join(', ')}',
      if (diet['저녁']?.isNotEmpty == true) '저녁: ${diet['저녁']!.join(', ')}',
    ].join('\n');

    final prompt = '''
오늘 먹은 식단:
$meals

위 식단을 한국인 영양소 섭취기준(KDRIs)에 맞춰 분석하고, 반드시 아래 구조로 4문장 이내로 작성해줘.
- 마크다운 기호(**, *, #, - 등)를 절대 사용하지 마. 순수 텍스트로만 작성해줘.
- 각 항목은 한 문장씩 줄바꿈(\n)으로 구분해서 작성해줘. 이모지 사용 금지.
- 첫 문장: 오늘 식단 총평 (잘 된 점 또는 전반적인 균형 평가)
- 두 번째 문장: 가장 부족한 영양소와 원인
- 세 번째 문장: 해당 영양소 보충 방법 (구체적인 음식 예시 포함)
- 네 번째 문장: 내일 식단 한 줄 제안
''';

    final response = await http.post(
      Uri.parse(_url),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $openAiApiKey',
      },
      body: jsonEncode({
        'model': 'gpt-4o',
        'messages': [
          {'role': 'system', 'content': _getNutriSystemPrompt(name)},
          {'role': 'user', 'content': prompt}
        ],
        'max_tokens': 500,
        'temperature': 0,
      }),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      return data['choices'][0]['message']['content'];
    } else {
      throw Exception('GPT 호출 실패: ${response.statusCode}');
    }
  }

  static Future<Map<String, dynamic>> handleFreeInput({
    required String userMessage,
    required List<String> genres,
    required String extraRequest,
    required List<String> ingredients,
    required List<Map<String, dynamic>> recentDiets,
    required String lackingNutrition,
    required String previousMenus,
    Map<String, dynamic>? profile,
    bool fridgeOnly = false,
  }) async {
    final genreText = genres.join(', ');
    final ingredientText =
        ingredients.isEmpty ? '특별히 없음' : ingredients.join(', ');
    final dietText = recentDiets.isEmpty
        ? '기록 없음'
        : recentDiets.map((d) {
            final date = d['date'] ?? '';
            final meals = (d['meals'] as List).join(', ');
            return '$date: $meals';
          }).join('\n');
    final profileText = profile != null
        ? [
            if ((profile['name'] as String? ?? '').isNotEmpty)
              '이름: ${profile['name']}',
            if ((profile['age'] as String? ?? '').isNotEmpty)
              '나이: ${profile['age']}세',
            if ((profile['gender'] as String? ?? '선택 안 함') != '선택 안 함')
              '성별: ${profile['gender']}',
            if ((profile['allergies'] as String? ?? '').isNotEmpty)
              '못 먹는 것(절대 포함 금지): ${profile['allergies']}',
          ].join(', ')
        : '';

    final prompt = '''
너는 레시피 추천 챗봇이야. 사용자 메시지를 분석해서 intent와 response를 정해줘.

사용자 메시지: "$userMessage"

판단 기준:
- intent가 "recipe"이면: 레시피 재추천 요청 또는 추천 조건 변경
- intent가 "food_question"이면: 음식/요리/식재료/영양 관련 질문
- intent가 "other"이면: 관련 없는 내용

intent가 "recipe"이면 response에 아래 컨텍스트로 메뉴 3개를 추천해줘.
응답 시 마크다운(**, ***, ###) 절대 사용하지 마. 순수 텍스트로만 답해줘.
반드시 아래 형식 그대로 사용해줘:

[영양 분석]
분석 내용

[추천 메뉴]
1. 메뉴명1
   - 재료: 전체 재료 목록
   - 구매 필요: 없음 또는 재료명

2. 메뉴명2
   - 재료: 전체 재료 목록
   - 구매 필요: 없음 또는 재료명

3. 메뉴명3
   - 재료: 전체 재료 목록
   - 구매 필요: 없음 또는 재료명

사용자 정보: ${profileText.isEmpty ? '없음' : profileText}
장르: $genreText
추가 요청: ${extraRequest.isEmpty ? '없음' : extraRequest} / $userMessage
냉장고 재료: $ingredientText
최근 식단 이력: $dietText
부족한 영양소: ${lackingNutrition.isEmpty ? '없음' : lackingNutrition}
이전 추천 메뉴 (중복 금지): ${previousMenus.isEmpty ? '없음' : previousMenus}
${fridgeOnly ? '냉장고 재료 외 식재료 절대 사용 금지. 기본 양념류만 예외.' : ''}

intent가 "food_question"이면 response에 친근하게 3문장 이내로 답해줘.
intent가 "other"이면 response에 "저는 레시피 추천만 도와드릴 수 있어요."라고 써줘.
''';

    // Structured Outputs: 자유 입력 처리 스키마 (strict)
    final responseFormat = {
      'type': 'json_schema',
      'json_schema': {
        'name': 'free_input',
        'strict': true,
        'schema': {
          'type': 'object',
          'additionalProperties': false,
          'properties': {
            'intent': {
              'type': 'string',
              'enum': ['recipe', 'food_question', 'other'],
            },
            'response': {'type': 'string'},
          },
          'required': ['intent', 'response'],
        },
      },
    };

    for (int attempt = 0; attempt < 2; attempt++) {
      try {
        final response = await http.post(
          Uri.parse(_url),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $openAiApiKey',
          },
          body: jsonEncode({
            'model': 'gpt-4o',
            'messages': [
              {'role': 'user', 'content': prompt}
            ],
            'max_tokens': 1200,
            'response_format': responseFormat,
          }),
        );

        if (response.statusCode != 200) {
          throw Exception('GPT 호출 실패: ${response.statusCode}');
        }

        final data = jsonDecode(utf8.decode(response.bodyBytes));
        final content = data['choices'][0]['message']['content'].trim();
        final cleaned = _extractJson(content);
        final parsed = jsonDecode(cleaned);
        return {
          'intent': parsed['intent']?.toString() ?? 'other',
          'response': parsed['response']?.toString() ?? '',
        };
      } catch (e) {
        debugPrint('자유 입력 파싱 실패 (시도 ${attempt + 1}/2): $e');
        if (attempt == 1) {
          return {'intent': 'other', 'response': '오류가 발생했어요. 다시 시도해줘요.'};
        }
      }
    }
    return {'intent': 'other', 'response': '오류가 발생했어요. 다시 시도해줘요.'};
  }

  static Future<String> judgeIntent({
    required String userMessage,
  }) async {
    final prompt = '''
사용자가 레시피 추천 챗봇에서 다음 메시지를 보냈어:
"$userMessage"

이 메시지가 아래 중 어느 카테고리에 해당하는지 딱 한 단어로만 답해줘. 다른 텍스트는 절대 포함하지 마.
- recipe: 레시피 추천 요청, 추천 조건 변경 요청
- food_question: 음식/요리/식재료/영양 관련 질문
- other: 그 외 관련 없는 내용
''';

    final response = await http.post(
      Uri.parse(_url),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $openAiApiKey',
      },
      body: jsonEncode({
        'model': 'gpt-4o',
        'messages': [
          {'role': 'user', 'content': prompt}
        ],
        'max_tokens': 10,
      }),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      return data['choices'][0]['message']['content'].trim().toLowerCase();
    } else {
      return 'other';
    }
  }

  static Future<String> answerFoodQuestion({
    required String question,
    String? name,
  }) async {
    final prompt = '''
레시피 추천 챗봇이야. 사용자가 음식/요리/식재료/영양 관련 질문을 했어.
질문: "$question"

3문장 이내로 답해줘.
''';

    final response = await http.post(
      Uri.parse(_url),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $openAiApiKey',
      },
      body: jsonEncode({
        'model': 'gpt-4o',
        'messages': [
          {'role': 'system', 'content': _getNutriSystemPrompt(name)},
          {'role': 'user', 'content': prompt}
        ],
        'max_tokens': 300,
      }),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      return data['choices'][0]['message']['content'];
    } else {
      throw Exception('GPT 호출 실패');
    }
  }

  static Future<String> getSuggestedRecipeForNotification({
    required List<String> ingredients,
  }) async {
    final ingredientText = ingredients.isEmpty ? '없음' : ingredients.join(', ');

    final prompt = '''
냉장고에 다음 재료가 있어: $ingredientText

이 재료들을 활용해서, 재료 딱 하나만 더 구매하면 바로 만들 수 있는 레시피 1개를 추천해줘.
아래 형식으로만 답해줘. 다른 텍스트는 절대 포함하지 마.
{레시피명} / 추가 필요 재료: {재료명 1개}

예시: 두부김치찌개 / 추가 필요 재료: 김치
''';

    final response = await http.post(
      Uri.parse(_url),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $openAiApiKey',
      },
      body: jsonEncode({
        'model': 'gpt-4o',
        'messages': [
          {'role': 'user', 'content': prompt}
        ],
        'max_tokens': 80,
        'temperature': 0.4,
      }),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      return data['choices'][0]['message']['content'].trim();
    } else {
      return '뉴트리가 레시피를 추천해 주겠음.';
    }
  }

  static Future<String> getDietAnalysis({
    required Map<String, List<String>> diet,
    required Map<String, dynamic> nutrients,
    String? name,
  }) async {
    final meals = [
      if (diet['아침']?.isNotEmpty == true) '아침: ${diet['아침']!.join(', ')}',
      if (diet['점심']?.isNotEmpty == true) '점심: ${diet['점심']!.join(', ')}',
      if (diet['저녁']?.isNotEmpty == true) '저녁: ${diet['저녁']!.join(', ')}',
    ].join('\n');

    final nutrientText = nutrients.entries
        .map((e) => '${e.key}: ${e.value}%')
        .join(', ');

    final prompt = '''
  오늘 식단:
  $meals

  추정된 영양소 수치 (KDRIs 기준 %):
  $nutrientText

  위 식단을 분석하여, 각 영양소 수치가 왜 이렇게 나왔는지 식재료 기준으로 설명해줘.
  - 마크다운 기호(**, *, #, - 등) 절대 사용하지 마. 순수 텍스트로만 작성해줘.
  - 이모지 사용 금지.
  - 3~4문장 이내로 작성해줘.
  - 수치가 높거나 낮은 주요 원인 위주로 설명해줘.
  ''';

    final response = await http.post(
      Uri.parse(_url),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $openAiApiKey',
      },
      body: jsonEncode({
        'model': 'gpt-4o',
        'messages': [
          {'role': 'system', 'content': _getNutriSystemPrompt(name)},
          {'role': 'user', 'content': prompt}
        ],
        'max_tokens': 400,
        'temperature': 0,
      }),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      return data['choices'][0]['message']['content'];
    } else {
      throw Exception('GPT 호출 실패');
    }
  }
}