import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart' as huge;
import 'package:cuqter/utils/responsive.dart';

class FaqPage extends StatefulWidget {
  const FaqPage({super.key});

  @override
  State<FaqPage> createState() => _FaqPageState();
}

class _FaqPageState extends State<FaqPage> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = "";
  String _selectedCategory = "All";

  final List<String> _categories = [
    "All",
    "General",
    "Appearance",
    "Storage",
    "Security",
  ];

  final List<Map<String, String>> _faqItems = [
    {
      "category": "General",
      "question": "What is Cuqter Messenger?",
      "answer":
          "Cuqter is a secure, next-generation messaging platform designed with premium customizable themes, rich media sharing features, and smart AI capabilities.",
    },
    {
      "category": "Appearance",
      "question": "How do I change the accent color of the application?",
      "answer":
          "Go to Settings > Appearance. You can choose from our curated color palette (Violet, Sky Blue, Emerald Green, Coral, etc.) to instantaneously update the whole app accent dynamically.",
    },
    {
      "category": "Appearance",
      "question": "Can I change the home screen launcher icon?",
      "answer":
          "Yes! In Settings > Appearance, scroll to the App Icon section. You can select custom launcher styles such as Classic Violet, Stealth Midnight, or Sunset Glow, and preview them live in the Home Screen Mockup.",
    },
    {
      "category": "Storage",
      "question": "How can I clear temporary cache files?",
      "answer":
          "Navigate to Settings > Storage & Data. In the total storage card, tap on 'Clear Temporary Cache' to delete non-essential cached media and log files. Tapping categories shows the size details.",
    },
    {
      "category": "Security",
      "question": "Are my chat conversations secure?",
      "answer":
          "Absolutely! Cuqter routes messages through real-time encrypted data sync channels and provides lock options to prevent unauthorized access to your account.",
    },
  ];

  List<Map<String, String>> get _filteredFaqs {
    return _faqItems.where((item) {
      final matchesCategory =
          _selectedCategory == "All" || item["category"] == _selectedCategory;
      final matchesSearch =
          item["question"]!.toLowerCase().contains(
            _searchQuery.toLowerCase(),
          ) ||
          item["answer"]!.toLowerCase().contains(_searchQuery.toLowerCase());
      return matchesCategory && matchesSearch;
    }).toList();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        title: Text(
          'FAQ',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: colorScheme.onSurface,
          ),
        ),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: IconThemeData(color: colorScheme.onSurface),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Column(
            children: [
              _buildSearchBar(colorScheme),
              _buildCategoryFilter(colorScheme),
              SizedBox(height: context.dp(4)),
              Expanded(
                child: _filteredFaqs.isEmpty
                    ? _buildEmptyState(colorScheme)
                    : ListView.builder(
                        padding: EdgeInsets.symmetric(
                          horizontal: context.dp(12),
                          vertical: context.dp(6),
                        ),
                        itemCount: _filteredFaqs.length,
                        itemBuilder: (context, index) {
                          final faq = _filteredFaqs[index];
                          return _buildFaqTile(faq, colorScheme);
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchBar(ColorScheme colorScheme) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        context.dp(12),
        context.dp(6),
        context.dp(12),
        context.dp(8),
      ),
      child: Container(
        decoration: BoxDecoration(
          color: colorScheme.onSurface.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(context.dp(16)),
          border: Border.all(
            color: colorScheme.onSurface.withValues(alpha: 0.06),
          ),
        ),
        child: TextField(
          controller: _searchController,
          style: TextStyle(fontSize: context.sp(14)),
          onChanged: (val) {
            setState(() {
              _searchQuery = val;
            });
          },
          decoration: InputDecoration(
            hintText: 'Search answers, keywords...',
            hintStyle: TextStyle(
              fontSize: context.sp(13),
              color: colorScheme.onSurface.withValues(alpha: 0.4),
            ),
            prefixIcon: Icon(
              Icons.search,
              size: context.dp(20),
              color: colorScheme.onSurface.withValues(alpha: 0.4),
            ),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: Icon(
                      Icons.clear,
                      size: context.dp(18),
                      color: colorScheme.onSurface.withValues(alpha: 0.4),
                    ),
                    onPressed: () {
                      _searchController.clear();
                      setState(() {
                        _searchQuery = "";
                      });
                    },
                  )
                : null,
            border: InputBorder.none,
            isDense: true,
            contentPadding: EdgeInsets.symmetric(vertical: context.dp(10)),
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryFilter(ColorScheme colorScheme) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.symmetric(horizontal: context.dp(12)),
      child: Row(
        children: _categories.map((cat) {
          final isSelected = _selectedCategory == cat;
          return Padding(
            padding: EdgeInsets.only(right: context.dp(8)),
            child: FilterChip(
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              selected: isSelected,
              label: Text(
                cat,
                textScaler: context.clampedTextScaler(maxScale: 1.15),
                style: TextStyle(
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  color: isSelected
                      ? colorScheme.onPrimary
                      : colorScheme.onSurface,
                  fontSize: context.sp(12),
                ),
              ),
              selectedColor: colorScheme.primary,
              backgroundColor: colorScheme.onSurface.withValues(alpha: 0.04),
              onSelected: (selected) {
                setState(() {
                  _selectedCategory = cat;
                });
              },
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(context.dp(16)),
                side: BorderSide(
                  color: isSelected
                      ? Colors.transparent
                      : colorScheme.onSurface.withValues(alpha: 0.06),
                ),
              ),
              showCheckmark: false,
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildFaqTile(Map<String, String> faq, ColorScheme colorScheme) {
    return Container(
      margin: EdgeInsets.only(bottom: context.dp(8)),
      decoration: BoxDecoration(
        color: colorScheme.onSurface.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(context.dp(16)),
        border: Border.all(
          color: colorScheme.onSurface.withValues(alpha: 0.05),
        ),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          dense: true,
          tilePadding: EdgeInsets.symmetric(
            horizontal: context.dp(12),
            vertical: context.dp(2),
          ),
          title: Text(
            faq["question"]!,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: context.sp(14),
            ),
          ),
          leading: Container(
            padding: EdgeInsets.all(context.dp(7)),
            decoration: BoxDecoration(
              color: colorScheme.primary.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.help_outline_rounded,
              color: colorScheme.primary,
              size: context.dp(17),
            ),
          ),
          childrenPadding: EdgeInsets.only(
            left: context.dp(14),
            right: context.dp(14),
            bottom: context.dp(12),
          ),
          expandedAlignment: Alignment.topLeft,
          children: [
            Text(
              faq["answer"]!,
              style: TextStyle(
                fontSize: context.sp(13),
                height: 1.45,
                color: colorScheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(ColorScheme colorScheme) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(context.dp(20)),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            huge.HugeIcon(
              icon: huge.HugeIcons.strokeRoundedHelpCircle,
              color: colorScheme.onSurface.withValues(alpha: 0.3),
              size: context.dp(50),
            ),
            SizedBox(height: context.dp(12)),
            Text(
              'No matching FAQ found',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: context.sp(15),
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
            SizedBox(height: context.dp(6)),
            Text(
              'Try adjusting your search terms or category filters',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: context.sp(12),
                color: colorScheme.onSurface.withValues(alpha: 0.4),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
