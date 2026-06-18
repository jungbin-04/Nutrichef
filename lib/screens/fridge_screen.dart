import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
class FridgeScreen extends StatefulWidget {
  const FridgeScreen({super.key});

  @override
  State<FridgeScreen> createState() => _FridgeScreenState();
}

class _FridgeScreenState extends State<FridgeScreen> {
  final TextEditingController _searchController = TextEditingController();
  String get _uid => FirebaseAuth.instance.currentUser!.uid;

  final List<String> _categories = [
    '전체', '채소', '과일', '육류', '해산물', '유제품',
    '곡물', '가공식품', '절임', '양념', '조미료', '기타'
  ];
  String _selectedCategory = '전체';
  String _sortOrder = '최근 추가순';

  bool _isSearching = false;
  String _searchQuery = '';

  final List<Map<String, dynamic>> _ingredients = [];
  List<Map<String, dynamic>> _allIngredients = [];

  static const Map<String, String> categoryIcons = {
    '채소': 'assets/icons/cabage.png',
    '과일': 'assets/icons/apple.png',
    '육류': 'assets/icons/meat.png',
    '해산물': 'assets/icons/fish.png',
    '유제품': 'assets/icons/milk.png',
    '곡물': 'assets/icons/rice.png',
    '가공식품': 'assets/icons/sausage.png',
    '절임': 'assets/icons/pickle.png',
    '양념': 'assets/icons/pepper.png',
    '조미료': 'assets/icons/salt.png',
    '기타': 'assets/icons/etc.png',
  };

  @override
  void initState() {
    super.initState();
    _loadIngredients();
    _loadIngredientsFromFirestore();
  }

  Future<void> _loadIngredients() async {
    final String data = await rootBundle.loadString('assets/ingredients.json');
    final List<dynamic> jsonList = jsonDecode(data);
    setState(() {
      _allIngredients = jsonList.map((e) => {
        'name': e['name'],
        'category': e['category'],
        'icon': Icons.kitchen,
      }).toList();
    });
  }

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Future<void> _saveIngredientToFirestore(Map<String, dynamic> ingredient) async {
    final now = DateTime.now();
    final purchaseDate =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final addedAt = now.millisecondsSinceEpoch;

    await _firestore.collection('users').doc(_uid).collection('ingredients').doc(ingredient['name']).set({
      'name': ingredient['name'],
      'category': ingredient['category'],
      'quantity': 1,
      'addedAt': addedAt,
      'purchaseDate': purchaseDate,
      'expiryDate': '-',
    });
  }

  Future<void> _deleteIngredientFromFirestore(String name) async {
    await _firestore.collection('users').doc(_uid).collection('ingredients').doc(name).delete();
  }

  Future<void> _loadIngredientsFromFirestore() async {
    final snapshot = await _firestore.collection('users').doc(_uid).collection('ingredients').get();
    setState(() {
      _ingredients.clear();
      for (final doc in snapshot.docs) {
        String category = doc.data().containsKey('category') ? doc['category'] : '기타';
        if (category == '수산물') category = '해산물';

        _ingredients.add({
          'name': doc['name'],
          'category': category,  
          'quantity': doc.data().containsKey('quantity') ? doc['quantity'] : 1,
          'addedAt': doc.data().containsKey('addedAt') ? doc['addedAt'] : 0,
          'purchaseDate': doc.data().containsKey('purchaseDate') ? doc['purchaseDate'] : '-',
          'expiryDate': doc.data().containsKey('expiryDate') ? doc['expiryDate'] : '-',
          'icon': Icons.kitchen,
        });
      }
    });
  }

  List<Map<String, dynamic>> get _filteredIngredients {
    List<Map<String, dynamic>> result = _ingredients.where((item) {
      final matchCategory =
          _selectedCategory == '전체' || item['category'] == _selectedCategory;
      final matchSearch = _searchQuery.isEmpty ||
          (item['name'] as String).contains(_searchQuery);
      return matchCategory && matchSearch;
    }).toList();

    switch (_sortOrder) {
      case '이름 순':
        result.sort((a, b) => a['name'].compareTo(b['name']));
        break;
      case '이름 역순':
        result.sort((a, b) => b['name'].compareTo(a['name']));
        break;
      case '최근 추가순':
        result.sort((a, b) => (b['addedAt'] ?? 0).compareTo(a['addedAt'] ?? 0));
        break;
      case '오래된 순':
        result.sort((a, b) => (a['addedAt'] ?? 0).compareTo(b['addedAt'] ?? 0));
        break;
    }

    return result;
  }

  void _showSearchDialog() {
    final TextEditingController dialogController = TextEditingController();
    String selectedCategory = '전체';
    final categories = ['전체', '채소', '과일', '육류', '해산물', '유제품', '곡물', '가공식품', '절임', '양념', '조미료', '기타'];

    List<Map<String, dynamic>> searchResults = _allIngredients
        .where((item) => !_ingredients.any((i) => i['name'] == item['name']))
        .toList()
      ..sort((a, b) => a['name'].compareTo(b['name']));

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
              ),
              child: Container(
                height: 500,
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    TextField(
                      controller: dialogController,
                      autofocus: false,
                      decoration: const InputDecoration(
                        hintText: '재료명으로 검색 가능',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged: (value) {
                        setModalState(() {
                          searchResults = _allIngredients
                              .where((item) =>
                                  (selectedCategory == '전체' || item['category'] == selectedCategory) &&
                                  item['name'].contains(value) &&
                                  !_ingredients.any((i) => i['name'] == item['name']))
                              .toList()
                            ..sort((a, b) => a['name'].compareTo(b['name']));
                        });
                      },
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 36,
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        itemCount: categories.length,
                        itemBuilder: (context, index) {
                          final cat = categories[index];
                          final isSelected = selectedCategory == cat;
                          return GestureDetector(
                            onTap: () {
                              setModalState(() {
                                selectedCategory = cat;
                                searchResults = _allIngredients
                                    .where((item) =>
                                        (cat == '전체' || item['category'] == cat) &&
                                        item['name'].contains(dialogController.text) &&
                                        !_ingredients.any((i) => i['name'] == item['name']))
                                    .toList()
                                  ..sort((a, b) => a['name'].compareTo(b['name']));
                              });
                            },
                            child: Container(
                              margin: const EdgeInsets.only(right: 6),
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              decoration: BoxDecoration(
                                color: isSelected ? const Color(0xFF3A3020) : const Color(0xFFBEBEB6),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Center(
                                child: Text(
                                  cat,
                                  style: TextStyle(
                                    color: isSelected ? Colors.white : const Color(0xFF4A4033),
                                    fontSize: 12,
                                    fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: ListView.builder(
                        itemCount: searchResults.length,
                        itemBuilder: (context, index) {
                          final item = searchResults[index];
                          return ListTile(
                            leading: Image.asset(
                              categoryIcons[item['category']] ?? 'assets/icons/etc.png',
                              width: 32,
                              height: 32,
                              errorBuilder: (context, error, stackTrace) =>
                                  const Icon(Icons.kitchen, size: 32),
                            ),
                            title: Text(item['name']),
                            subtitle: Text(item['category']),
                            onTap: () {
                              final itemWithTime = {
                                ...item,
                                'addedAt': DateTime.now().millisecondsSinceEpoch,
                                'purchaseDate':
                                    '${DateTime.now().year}-${DateTime.now().month.toString().padLeft(2, '0')}-${DateTime.now().day.toString().padLeft(2, '0')}',
                                'expiryDate': '-',
                                'quantity': 1,
                              };
                              setState(() {
                                _ingredients.add(itemWithTime);
                              });
                              _saveIngredientToFirestore(itemWithTime);
                              Navigator.pop(context);
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF4A5E2F),
        toolbarHeight: 80,
        title: _isSearching
            ? TextField(
                controller: _searchController,
                autofocus: false,
                style: const TextStyle(color: Color(0xFF3A3020)),
                decoration: const InputDecoration(
                  hintText: '냉장고 재료 검색',
                  hintStyle: const TextStyle(color: Color(0xFF8A7A4A)), 
                  border: InputBorder.none,
                ),
                onChanged: (val) => setState(() => _searchQuery = val),
              )
            : const Text(
                '냉장고',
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
              _isSearching ? Icons.close : Icons.search,
              color: Colors.white,
            ),
            onPressed: () {
              setState(() {
                _isSearching = !_isSearching;
                if (!_isSearching) {
                  _searchQuery = '';
                  _searchController.clear();
                }
              });
            },
          ),
          if (!_isSearching)
            IconButton(
              icon: const Icon(Icons.sort, color: Colors.white),
              onPressed: _showSortDialog,
            ),
        ],
      ),
      body: Column(
        children: [
          // 카테고리 필터
          SizedBox(
            height: 50,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              itemCount: _categories.length,
              itemBuilder: (context, index) {
                final category = _categories[index];
                final isSelected = _selectedCategory == category;
                return GestureDetector(
                  onTap: () {
                    setState(() {
                      _selectedCategory = category;
                    });
                  },
                  child: Container(
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? const Color(0xFF3A3020)  
                        : const Color.fromARGB(255, 190, 190, 182),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Center(
                      child: Text(
                        category,
                        style: TextStyle(
                          color: isSelected ? Colors.white : Colors.black,
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          // 재료 목록
          Expanded(
            child: _filteredIngredients.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.kitchen, size: 64, color: const Color(0xFF3A3020)),  
                        const SizedBox(height: 12),
                        Text(
                          _searchQuery.isNotEmpty ? '일치하는 재료 없음' : '재료 추가 요망',
                          style: const TextStyle(color: Color(0xFF3A3020), fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: _filteredIngredients.length,
                    itemBuilder: (context, index) {
                      final item = _filteredIngredients[index];
                      final iconPath =
                          categoryIcons[item['category']] ?? 'assets/icons/etc.png';
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => _showEditDialog(item),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            child: Row(
                              children: [
                                Image.asset(iconPath, width: 36, height: 36,
                                    errorBuilder: (c, e, s) => const Icon(Icons.kitchen, size: 36)),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(item['name'],
                                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                                ),
                                SizedBox(
                                  width: 90,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text('구매일자: ${item['purchaseDate'] ?? '-'}',
                                          style: TextStyle(fontSize: 8, color: Colors.grey[600])),
                                      Text('유통기한: ${item['expiryDate'] ?? '-'}',
                                          style: TextStyle(
                                            fontSize: 8,
                                            color: _isExpiringSoon(item['expiryDate'])
                                                ? const Color(0xFFB85450)
                                                : Colors.grey[600],
                                          )),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                GestureDetector(
                                  onTap: () {
                                    setState(() {
                                      final qty = item['quantity'] ?? 1;
                                      if (qty <= 1) {
                                        _ingredients.removeWhere((i) => i['name'] == item['name']);
                                        _deleteIngredientFromFirestore(item['name']);
                                      } else {
                                        item['quantity'] = qty - 1;
                                        _updateIngredientQuantity(item['name'], qty - 1);
                                      }
                                    });
                                  },
                                  child: const Padding(
                                    padding: EdgeInsets.all(5),
                                    child: Icon(Icons.remove_circle_outline,
                                        color: Color(0xFF4A5E2F), size: 18),
                                  ),
                                ),
                                const SizedBox(width: 2),
                                Text('${item['quantity'] ?? 1}',
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                                const SizedBox(width: 2),
                                GestureDetector(
                                  onTap: () {
                                    setState(() {
                                      final qty = item['quantity'] ?? 1;
                                      item['quantity'] = qty + 1;
                                      _updateIngredientQuantity(item['name'], qty + 1);
                                    });
                                  },
                                  child: const Padding(
                                    padding: EdgeInsets.all(5),
                                    child: Icon(Icons.add_circle_outline,
                                        color: Color(0xFF4A5E2F), size: 18),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                GestureDetector(
                                  onTap: () {
                                    setState(() {
                                      _ingredients.removeWhere((i) => i['name'] == item['name']);
                                    });
                                    _deleteIngredientFromFirestore(item['name']);
                                  },
                                  child: const Padding(
                                    padding: EdgeInsets.all(5),
                                    child: Icon(Icons.delete_outline,
                                        color: Color(0xFFB85450), size: 18),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showSearchDialog,
        backgroundColor: const Color(0xFF4A5E2F),
        child: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }

  Future<void> _updateIngredientQuantity(String name, int quantity) async {
    await _firestore.collection('users').doc(_uid).collection('ingredients').doc(name).update({
      'quantity': quantity,
    });
  }

  void _showSortDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('정렬'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: ['이름 순', '이름 역순', '최근 추가순', '오래된 순'].map((sort) {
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

  void _showEditDialog(Map<String, dynamic> item) {
    final purchaseController =
        TextEditingController(text: item['purchaseDate'] ?? '');
    final expiryController = TextEditingController(
        text: item['expiryDate'] == '-' ? '' : item['expiryDate'] ?? '');

    String formatDate(String value) {
      final digits = value.replaceAll('-', '');
      if (digits.length <= 4) return digits;
      if (digits.length <= 6)
        return '${digits.substring(0, 4)}-${digits.substring(4)}';
      return '${digits.substring(0, 4)}-${digits.substring(4, 6)}-${digits.substring(6, digits.length.clamp(0, 8))}';
    }

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(item['name']),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: purchaseController,
              keyboardType: TextInputType.number,
              maxLength: 10,
              decoration: const InputDecoration(
                labelText: '구매일',
                hintText: 'YYYY-MM-DD',
                border: OutlineInputBorder(),
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                counterText: '',
              ),
              onChanged: (value) {
                final formatted = formatDate(value.replaceAll('-', ''));
                if (formatted != value) {
                  purchaseController.value = TextEditingValue(
                    text: formatted,
                    selection:
                        TextSelection.collapsed(offset: formatted.length),
                  );
                }
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: expiryController,
              keyboardType: TextInputType.number,
              maxLength: 10,
              decoration: const InputDecoration(
                labelText: '유통기한',
                hintText: 'YYYY-MM-DD',
                border: OutlineInputBorder(),
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                counterText: '',
              ),
              onChanged: (value) {
                final formatted = formatDate(value.replaceAll('-', ''));
                if (formatted != value) {
                  expiryController.value = TextEditingValue(
                    text: formatted,
                    selection:
                        TextSelection.collapsed(offset: formatted.length),
                  );
                }
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('취소', style: TextStyle(color: Colors.grey)),
          ),
          TextButton(
            onPressed: () async {
              final purchase = purchaseController.text.trim();
              final expiry = expiryController.text.trim();
              setState(() {
                item['purchaseDate'] = purchase.isEmpty ? '-' : purchase;
                item['expiryDate'] = expiry.isEmpty ? '-' : expiry;
              });
              await _firestore
                  .collection('users').doc(_uid).collection('ingredients')
                  .doc(item['name'])
                  .update({
                'purchaseDate': purchase.isEmpty ? '-' : purchase,
                'expiryDate': expiry.isEmpty ? '-' : expiry,
              });
              if (mounted) Navigator.pop(context);
            },
            child: const Text('저장',
                style: TextStyle(color: Color(0xFF4A5E2F))),
          ),
        ],
      ),
    );
  }

  bool _isExpiringSoon(String? expiryDate) {
    if (expiryDate == null || expiryDate == '-') return false;
    try {
      final parts = expiryDate.split('-');
      if (parts.length != 3) return false;
      final expiry = DateTime(
        int.parse(parts[0]),
        int.parse(parts[1]),
        int.parse(parts[2]),
      );
      final daysLeft = expiry.difference(DateTime.now()).inDays;
      return daysLeft <= 3;
    } catch (e) {
      return false;
    }
  }
}