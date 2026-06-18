import 'package:flutter/material.dart';

class FavoritesScreen extends StatefulWidget {
  final List<Map<String, dynamic>> favorites;
  final Function(String) onRemoveFavorite;
  final Function(String, String)? onAddToCalendar;

  const FavoritesScreen({
    super.key,
    required this.favorites,
    required this.onRemoveFavorite,
    this.onAddToCalendar,
  });

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  String _sortOrder = '최근 저장순';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  List<Map<String, dynamic>> get _filteredFavorites {
    List<Map<String, dynamic>> result = widget.favorites.where((item) {
      if (_searchQuery.isEmpty) return true;
      return (item['title'] ?? '').contains(_searchQuery);
    }).toList();

    switch (_sortOrder) {
      case '이름 순':
        result.sort((a, b) => (a['title'] ?? '').compareTo(b['title'] ?? ''));
        break;
      case '이름 역순':
        result.sort((a, b) => (b['title'] ?? '').compareTo(a['title'] ?? ''));
        break;
      case '최근 저장순':
        break;
      case '오래된 순':
        result = result.reversed.toList();
        break;
    }

    return result;
  }

  void _showSortDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('정렬'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: ['최근 저장순', '오래된 순', '이름 순', '이름 역순'].map((sort) {
            return RadioListTile<String>(
              title: Text(sort),
              value: sort,
              groupValue: _sortOrder,
              activeColor: const Color(0xFF4A5E2F),
              onChanged: (val) {
                setState(() => _sortOrder = val!);
                Navigator.pop(context);
              },
            );
          }).toList(),
        ),
      ),
    );
  }

  void _showMealTimeDialog(BuildContext context, Map<String, dynamic> item) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('끼니 선택'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: ['아침', '점심', '저녁'].map((meal) {
            return ListTile(
              title: Text(meal),
              onTap: () {
                Navigator.pop(context);
                widget.onAddToCalendar?.call(item['title'] ?? '', meal);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('$meal 식단 기록 완료.')),
                );
              },
            );
          }).toList(),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF4A5E2F),
        toolbarHeight: 80,
        title: const Text(
          '즐겨찾기',
          style: TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.sort, color: Colors.white),
            onPressed: _showSortDialog, 
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: '레시피 검색',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          setState(() {
                            _searchQuery = '';
                            _searchController.clear();
                          });
                        },
                      )
                    : null,
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFF3A3020), width: 2),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFF3A3020), width: 2),
                ),
                filled: true,
                fillColor: const Color(0xFFFAF5E4),
              ),
              onChanged: (value) {
                setState(() => _searchQuery = value);
              },
            ),
          ),
          Expanded(
            child: _filteredFavorites.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.star_border, size: 64, color: const Color(0xFF3A3020)),
                        const SizedBox(height: 12),
                        Text(
                          _searchQuery.isNotEmpty ? '일치하는 결과 없음' : '저장된 레시피 없음',
                          style: const TextStyle(color: Color(0xFF3A3020), fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        if (_searchQuery.isEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            '레시피 추천 탭에서 뉴트리에게 추천 받을 것',
                            style: TextStyle(color: Color(0xFF3A3020), fontSize: 13),
                          ),
                        ],
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: _filteredFavorites.length,
                    itemBuilder: (context, index) {
                      final item = _filteredFavorites[index];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 4,
                          ),
                          leading: const Icon(Icons.restaurant_menu,
                              color: Color.fromARGB(255, 137, 176, 109), size: 28),
                          title: Text(
                            item['title'] ?? '',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold),
                          ),
                          onTap: () {
                            showDialog(
                              context: context,
                              builder: (context) => AlertDialog(
                                title: Text(
                                  item['title'] ?? '',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                                content: SingleChildScrollView(
                                  child: Text(
                                    (item['description'] ?? '')
                                        .replaceAll(
                                            RegExp(r'^\[.*?\]\n\n'), ''),
                                    style: const TextStyle(
                                        fontSize: 14, height: 1.6),
                                  ),
                                ),
                                actionsAlignment: MainAxisAlignment.spaceBetween,
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(context),
                                    child: const Text('닫기', style: TextStyle(color: Colors.grey)),
                                  ),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      TextButton(
                                        onPressed: () async {
                                          Navigator.pop(context);
                                          final confirm = await showDialog<bool>(
                                            context: context,
                                            builder: (context) => AlertDialog(
                                              title: const Text('삭제 확인'),
                                              content: Text('${item['title']} 를 즐겨찾기에서 삭제할까요?'),
                                              actions: [
                                                TextButton(
                                                  onPressed: () => Navigator.pop(context, false),
                                                  child: const Text('취소', style: TextStyle(color: Colors.grey)),
                                                ),
                                                TextButton(
                                                  onPressed: () => Navigator.pop(context, true),
                                                  child: const Text('삭제', style: TextStyle(color: Color(0xFFB85450))),
                                                ),
                                              ],
                                            ),
                                          );
                                          if (confirm == true) {
                                            widget.onRemoveFavorite(item['id']);
                                          }
                                        },
                                        child: const Text('삭제', style: TextStyle(color: Color(0xFFB85450))),
                                      ),
                                      TextButton(
                                        onPressed: () {
                                          Navigator.pop(context);
                                          _showMealTimeDialog(context, item);
                                        },
                                        child: const Text('캘린더에 기록', style: TextStyle(color: Color(0xFF4A5E2F))),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}