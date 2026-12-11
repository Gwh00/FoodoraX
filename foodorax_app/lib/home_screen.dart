import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:async';
import 'mystery_box_screen.dart';
import 'order_history_screen.dart';
import 'package:url_launcher/link.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin {
  final int currentUserId = 2;
  List availableMeals = [];
  bool isLoading = true;
  late TabController _tabController;
  Timer? _timer;

  static const String _customerFeedbackFormUrl =
      'https://docs.google.com/forms/d/e/1FAIpQLSe8NHXaULNjlvSlkIPyfSifJNbRHLqUaPMF_GNcEuVjJb6mNw/viewform?usp=publish-editor';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    fetchMeals();

    _timer = Timer.periodic(const Duration(seconds: 4), (timer) {
      if (mounted) {
        fetchMealsSilently();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _tabController.dispose();
    super.dispose();
  }

  Future<void> fetchMeals() async {
    setState(() => isLoading = true);
    try {
      final response = await http.get(Uri.parse('http://127.0.0.1:3000/api/meals'));
      final data = jsonDecode(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        setState(() {
          availableMeals = data['data'];
          isLoading = false;
        });
      } else {
        setState(() => isLoading = false);
      }
    } catch (e) {
      setState(() => isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading meals: $e'), backgroundColor: Colors.redAccent),
        );
      }
    }
  }

  Future<void> fetchMealsSilently() async {
    try {
      final response = await http.get(Uri.parse('http://127.0.0.1:3000/api/meals'));
      final data = jsonDecode(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        if (mounted) {
          setState(() {
            availableMeals = data['data'];
          });
        }
      }
    } catch (e) {
      // 
    }
  }

  Future<void> purchaseMeal(Map meal) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(child: CircularProgressIndicator(color: Colors.deepOrange)),
    );

    try {
      final response = await http.post(
        Uri.parse('http://127.0.0.1:3000/api/orders'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'user_id': currentUserId,
          'meal_id': meal['meal_id'],
          'quantity': 1,
          'total_amount': meal['discounted_price'],
        }),
      );

      if (mounted) Navigator.of(context).pop();
      final data = jsonDecode(response.body);

      if (response.statusCode == 200 && data['success'] == true) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Successfully rescued: ${meal['name']}!'), backgroundColor: Colors.green),
          );
          fetchMeals();
        }
      } else {
        throw Exception(data['message']);
      }
    } catch (e) {
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to purchase: $e'), backgroundColor: Colors.redAccent),
        );
      }
    }
  }

  void showPurchaseDialog(Map meal) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm Purchase', style: TextStyle(color: Colors.deepOrange)),
        content: Text('Do you want to rescue "${meal['name']}" for RM ${meal['discounted_price']}?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).pop();
              purchaseMeal(meal);
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.deepOrange, foregroundColor: Colors.white),
            child: const Text('Confirm Buy'),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryGrid(String category) {
    List categoryMeals = availableMeals.where((meal) => (meal['category'] ?? 'Food') == category).toList();

    if (categoryMeals.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inbox_outlined, size: 60, color: Colors.grey.shade400),
            const SizedBox(height: 16),
            Text('No $category available right now.', style: const TextStyle(color: Colors.grey, fontSize: 16)),
          ],
        ),
      );
    }

    double screenWidth = MediaQuery.of(context).size.width;
    int crossAxisCount = screenWidth > 1200 ? 5 : (screenWidth > 900 ? 4 : (screenWidth > 600 ? 3 : 2));
    double childAspectRatio = screenWidth > 600 ? 0.8 : 0.65;

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 84),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
        childAspectRatio: childAspectRatio,
      ),
      itemCount: categoryMeals.length,
      itemBuilder: (context, index) {
        final meal = categoryMeals[index];
        final imageUrl = meal['image_url'];
        final bool hasDiscount = meal['original_price'].toString() != meal['discounted_price'].toString();

        return Card(
          elevation: 3,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => showPurchaseDialog(meal),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Container(
                    width: double.infinity,
                    color: Colors.grey.shade200,
                    child: imageUrl != null && imageUrl.isNotEmpty
                        ? Image.network('http://127.0.0.1:3000$imageUrl', fit: BoxFit.cover)
                        : Icon(Icons.fastfood, size: 50, color: Colors.grey.shade400),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(meal['restaurant_name'] ?? 'Restaurant', style: TextStyle(color: Colors.grey.shade600, fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 4),
                      Text(meal['name'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15), maxLines: 2, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 8),
                      if (hasDiscount)
                        Text('RM ${meal['original_price']}', style: const TextStyle(decoration: TextDecoration.lineThrough, color: Colors.grey, fontSize: 12)),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('RM ${meal['discounted_price']}', style: const TextStyle(color: Colors.deepOrange, fontWeight: FontWeight.bold, fontSize: 16)),
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(color: Colors.deepOrange.shade100, shape: BoxShape.circle),
                            child: const Icon(Icons.add_shopping_cart, size: 18, color: Colors.deepOrange),
                          )
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'FoodoraX - Deals',
          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
        ),
        backgroundColor: Colors.deepOrange,
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.receipt_long, color: Colors.white),
            tooltip: 'My Orders',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const OrderHistoryScreen(),
                ),
              );
            },
          ),
        ],
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator(color: Colors.deepOrange))
          : Column(
              children: [
                GestureDetector(
                  onTap: () {
                    Navigator.push(context, MaterialPageRoute(builder: (context) => const MysteryBoxScreen()));
                  },
                  child: Container(
                    margin: const EdgeInsets.all(12),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [Colors.deepOrange, Colors.orangeAccent]),
                      borderRadius: BorderRadius.circular(15),
                      boxShadow: [BoxShadow(color: Colors.orange.withOpacity(0.3), blurRadius: 8, offset: const Offset(0, 4))],
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.card_giftcard, color: Colors.white, size: 40),
                        SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('AI Mystery Box 🎁', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                              SizedBox(height: 4),
                              Text('Tap to unwrap surprise combos at huge discounts!', style: TextStyle(color: Colors.white70, fontSize: 13)),
                            ],
                          ),
                        ),
                        Icon(Icons.arrow_forward_ios, color: Colors.white, size: 16),
                      ],
                    ),
                  ),
                ),
                Container(
                  color: Colors.white,
                  child: TabBar(
                    controller: _tabController,
                    labelColor: Colors.deepOrange,
                    unselectedLabelColor: Colors.grey,
                    indicatorColor: Colors.deepOrange,
                    indicatorWeight: 3,
                    tabs: const [
                      Tab(text: 'Food 🍔'),
                      Tab(text: 'Beverage 🥤'),
                      Tab(text: 'Dessert 🍰'),
                    ],
                  ),
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildCategoryGrid('Food'),
                      _buildCategoryGrid('Beverage'),
                      _buildCategoryGrid('Dessert'),
                    ],
                  ),
                ),
              ],
            ),

      floatingActionButton: Link(
        uri: Uri.parse(_customerFeedbackFormUrl),
        target: LinkTarget.blank,
        builder: (context, followLink) {
          return FloatingActionButton(
            heroTag: null,
            onPressed: followLink,
            backgroundColor: Colors.deepOrange,
            foregroundColor: Colors.white,
            tooltip: 'Send Feedback to Merchant',
            child: const Icon(Icons.feedback_outlined),
          );
        },
      ),
    );
  }
}