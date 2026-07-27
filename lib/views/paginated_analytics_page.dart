import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:expressive_refresh/expressive_refresh.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:provider/provider.dart' as legacy_provider;
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:fluttertoast/fluttertoast.dart';
import '../viewmodels/member_viewmodel.dart';
import '../models/member.dart';
import 'renewal_page.dart';

class PaginatedAnalyticsPage extends ConsumerStatefulWidget {
  const PaginatedAnalyticsPage({super.key});

  @override
  ConsumerState<PaginatedAnalyticsPage> createState() => _PaginatedAnalyticsPageState();
}

class _PaginatedAnalyticsPageState extends ConsumerState<PaginatedAnalyticsPage> {
  static final DateFormat _dateFormatter = DateFormat('d-M-yyyy');

  Timer? _debounceTimer;
  final ValueNotifier<Set<String>> _expandedIds = ValueNotifier(<String>{});

  final List<ExpiryRange> _expiryRanges = [
    const ExpiryRange('All', 1, 90),
    const ExpiryRange('1–10 days', 1, 10),
    const ExpiryRange('11–20 days', 11, 20),
    const ExpiryRange('21–30 days', 21, 30),
    const ExpiryRange('31–60 days', 31, 60),
    const ExpiryRange('61–90 days', 61, 90),
  ];

  final Map<String, int> _feePlans = {
    'Weight_Month': 600,
    'Weight_Quarterly': 1600,
    'Weight_HalfYear': 3200,
    'Weight_Yearly': 6500,
    'Cardio_Weight_Month': 800,
    'Cardio_Weight_Quarterly': 2100,
    'Cardio_Weight_HalfYear': 4400,
    'Cardio_Weight_Yearly': 8600,
  };

  bool _isSearching = false;
  final Map<String, int> _planToMonths = {
    'Weight_Month': 1,
    'Weight_Quarterly': 3,
    'Weight_HalfYear': 6,
    'Weight_Yearly': 12,
    'Cardio_Weight_Month': 1,
    'Cardio_Weight_Quarterly': 3,
    'Cardio_Weight_HalfYear': 6,
    'Cardio_Weight_Yearly': 12,
  };

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  ExpiryRange? _selectedRange;

  @override
  void dispose() {
    _searchController.dispose();
    _debounceTimer?.cancel();
    _expandedIds.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _selectedRange = _expiryRanges[0];
  }

  DateTime _addMonths(DateTime date, int months) {
    var year = date.year;
    var month = date.month + months;
    var day = date.day;
    while (month > 12) {
      year += 1;
      month -= 12;
    }
    while (month < 1) {
      year -= 1;
      month += 12;
    }
    final daysInTargetMonth = DateTime(year, month + 1, 0).day;
    if (day > daysInTargetMonth) day = daysInTargetMonth;
    return DateTime(year, month, day);
  }



  void _showSnackBar(
    BuildContext context,
    String message, {
    bool isError = false,
  }) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: TextStyle(fontSize: 13.sp)),
        backgroundColor: isError ? Colors.red : const Color(0xFFC3F400),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  String? _normalizePhone(String contact) {
    final digits = contact.replaceAll(RegExp(r'[^\d]'), '');
    if (digits.isEmpty) return null;
    return digits.length == 10 ? '91$digits' : digits;
  }

  String _buildReminderMessage(Member member) {
    final dueDate = member.membershipExpiryDate ?? DateTime.now();
    return '''Hi *${member.name}*,
This is a reminder that your Gym Membership Fee Is Due On *${_dateFormatter.format(dueDate)}*
Please Make your Payment online using the QR code or at the front desk to avoid any Interruption
In your Membership 

In Case you have already paid the fee than please Inform To the Front desk  
or If you are not coming to the gym than reply on this message 

Thank You 
LIONS GYM''';
  }

  Future<void> _sendWhatsApp(Member member) async {
    final phone = _normalizePhone(member.contactNumber);
    if (phone == null) {
      _showSnackBar(context, "Invalid phone number", isError: true);
      return;
    }

    final message = _buildReminderMessage(member);
    await Clipboard.setData(ClipboardData(text: message));

    final url = Uri.parse('https://wa.me/$phone?');

    if (await canLaunchUrl(url)) {
      await launchUrl(url);
      Fluttertoast.showToast(
        msg: "💬 WhatsApp opened",
        gravity: ToastGravity.BOTTOM,
        backgroundColor: Colors.green,
        textColor: Colors.white,
        fontSize: 13.sp,
      );
    } else {
      _showSnackBar(context, "Could not open WhatsApp", isError: true);
    }
  }

  Widget _buildMemberCard(Member member, Set<String> expandedIds) {
    final expiryDate = member.membershipExpiryDate;
    final daysExpired = expiryDate != null
        ? DateTime.now().difference(expiryDate).inDays
        : 0;
    final isExpanded = expandedIds.contains(member.id);

    String planName = 'N/A';
    final feeCols = [
      'Weight_Month',
      'Weight_Quarterly',
      'Weight_HalfYear',
      'Weight_Yearly',
      'Cardio_Weight_Month',
      'Cardio_Weight_Quarterly',
      'Cardio_Weight_HalfYear',
      'Cardio_Weight_Yearly',
    ];
    for (var col in feeCols) {
      if (member.data.containsKey(col) &&
          member.data[col]?.toString().isNotEmpty == true &&
          member.data[col]?.toString() != '0') {
        planName = col;
        break;
      }
    }

    Widget buildInitialsAvatar(String name) {
      final initials = name.split(' ').map((e) => e.isNotEmpty ? e[0] : '').take(2).join().toUpperCase();
      return Container(
        color: const Color(0xFF3A1F1F),
        child: Center(
          child: Text(
            initials.isNotEmpty ? initials : '?',
            style: GoogleFonts.anton(
              color: const Color(0xFFFFA5A5),
              fontWeight: FontWeight.w600,
              fontSize: 18.sp,
              letterSpacing: 1,
            ),
          ),
        ),
      );
    }

    final imageUrl = member.imageUrl;
    final srNo = member.data['Sr_No']?.toString() ?? member.id;

    return Container(
      margin: EdgeInsets.only(bottom: 12.h),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1A),
        border: Border.all(color: Colors.white.withOpacity(0.08), width: 1),
        borderRadius: BorderRadius.circular(8.w),
      ),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              onTap: () {
                final ids = {..._expandedIds.value};
                if (ids.contains(member.id)) {
                  ids.remove(member.id);
                } else {
                  ids.add(member.id);
                }
                _expandedIds.value = ids;
              },
              child: Padding(
                padding: EdgeInsets.all(16.w),
                child: Row(
                  children: [
                    // Avatar
                    Container(
                      width: 48.w,
                      height: 48.w,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4.w),
                        border: Border.all(color: Colors.white.withOpacity(0.1), width: 1),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(3.w),
                        child: imageUrl != null
                            ? CachedNetworkImage(
                                imageUrl: imageUrl,
                                fit: BoxFit.cover,
                                placeholder: (context, url) => buildInitialsAvatar(member.name),
                                errorWidget: (context, url, error) => buildInitialsAvatar(member.name),
                              )
                            : buildInitialsAvatar(member.name),
                      ),
                    ),
                    SizedBox(width: 12.w),
                    // Name & Details
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            member.name.toUpperCase(),
                            style: GoogleFonts.anton(
                              textStyle: TextStyle(
                                fontSize: 16.sp,
                                color: Colors.white,
                                letterSpacing: 0.5,
                                height: 1.2,
                              ),
                            ),
                          ),
                          SizedBox(height: 2.h),
                          Text(
                            'ID: $srNo',
                            style: GoogleFonts.jetBrainsMono(
                              textStyle: TextStyle(
                                fontSize: 11.sp,
                                color: const Color(0xFFC4C9AC),
                              ),
                            ),
                          ),
                          SizedBox(height: 2.h),
                          Text(
                            'EXPIRED: $daysExpired Days Ago'.toUpperCase(),
                            style: GoogleFonts.jetBrainsMono(
                              textStyle: TextStyle(
                                fontSize: 10.sp,
                                fontWeight: FontWeight.bold,
                                color: const Color(0xFFFFA5A5),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Actions row
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: Icon(Icons.sync, size: 20.w, color: const Color(0xFFC3F400)),
                          tooltip: 'Renew Membership',
                          onPressed: () async {
                            final result = await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => RenewalPage(member: member),
                              ),
                            );
                            if (result == true && context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Membership renewed successfully'),
                                  backgroundColor: Color(0xFFC3F400),
                                ),
                              );
                            }
                          },
                          style: IconButton.styleFrom(
                            backgroundColor: const Color(0xFFC3F400).withOpacity(0.1),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(4.w),
                            ),
                          ),
                        ),
                        if (member.contactNumber.isNotEmpty) ...[
                          SizedBox(width: 8.w),
                          IconButton(
                            icon: Icon(Icons.chat_bubble_outline, size: 20.w, color: const Color(0xFF25D366)),
                            tooltip: 'Send WhatsApp',
                            onPressed: () => _sendWhatsApp(member),
                            style: IconButton.styleFrom(
                              backgroundColor: const Color(0xFF25D366).withOpacity(0.1),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(4.w),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
    
            if (isExpanded) ...[
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 16.w),
                child: Divider(color: Colors.white.withOpacity(0.05), height: 1),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 16.h),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _buildInfoItem(
                            'Plan Type',
                            planName.replaceAll('_', ' ').toUpperCase(),
                            const Color(0xFFE5E2E1),
                          ),
                        ),
                        Expanded(
                          child: _buildInfoItem(
                            'Membership Fee',
                            '₹${member.membershipFees.toStringAsFixed(0)}',
                            const Color(0xFFC3F400),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 12.h),
                    Row(
                      children: [
                        Expanded(
                          child: _buildInfoItem(
                            'Expired On',
                            expiryDate != null ? _dateFormatter.format(expiryDate) : 'N/A',
                            const Color(0xFFFFA5A5),
                          ),
                        ),
                        Expanded(
                          child: _buildInfoItem(
                            'Contact Number',
                            member.contactNumber.isNotEmpty ? member.contactNumber : 'N/A',
                            const Color(0xFFE5E2E1),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInfoItem(String label, String value, Color valueColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: GoogleFonts.jetBrainsMono(
            fontSize: 9.sp,
            color: const Color(0xFF8E9379),
            fontWeight: FontWeight.bold,
          ),
        ),
        SizedBox(height: 2.h),
        Text(
          value,
          style: TextStyle(
            fontSize: 13.sp,
            fontWeight: FontWeight.w600,
            color: valueColor,
          ),
        ),
      ],
    );
  }

  Widget _buildFilterChip(ExpiryRange range) {
    final isSelected = _selectedRange == range;
    return ChoiceChip(
      label: Text(range.label.toUpperCase()),
      selected: isSelected,
      onSelected: (selected) {
        if (selected) {
          setState(() {
            _selectedRange = range;
          });
          legacy_provider.Provider.of<MemberViewModel>(context, listen: false).resetExpiredPagination(
            search: _searchQuery,
            range: range,
          );
        }
      },
      labelStyle: GoogleFonts.jetBrainsMono(
        fontSize: 10.sp,
        fontWeight: FontWeight.bold,
        color: isSelected ? const Color(0xFF161E00) : const Color(0xFFE5E2E1),
      ),
      backgroundColor: const Color(0xFF131313),
      selectedColor: const Color(0xFFC3F400),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(4.w),
        side: BorderSide(
          color: isSelected ? const Color(0xFFC3F400) : Colors.white.withOpacity(0.08),
          width: 1,
        ),
      ),
      showCheckmark: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return legacy_provider.Consumer<MemberViewModel>(
      builder: (context, viewModel, child) {
        if (!viewModel.isUploadComplete) {
          return const Scaffold(
            backgroundColor: Color(0xFF0A0A0A),
            body: Center(child: CircularProgressIndicator(color: Color(0xFFC3F400))),
          );
        }

        final filteredMembers = viewModel.getExpiredMembers(
          search: _searchQuery,
          range: _selectedRange,
        );

        return Scaffold(
          backgroundColor: const Color(0xFF0A0A0A),
          appBar: AppBar(
            title: _isSearching
                ? TextField(
                    controller: _searchController,
                    autofocus: true,
                    style: GoogleFonts.jetBrainsMono(color: Colors.white, fontSize: 13.sp, fontWeight: FontWeight.bold),
                    decoration: InputDecoration(
                      hintText: 'SEARCH BY NAME OR PHONE...',
                      hintStyle: GoogleFonts.jetBrainsMono(
                        color: const Color(0xFF8E9379),
                        fontSize: 12.sp,
                      ),
                      border: InputBorder.none,
                    ),
                    onChanged: (value) {
                      _debounceTimer?.cancel();
                      _debounceTimer = Timer(
                        const Duration(milliseconds: 300),
                        () {
                          if (mounted) {
                            final query = value.trim();
                            setState(() => _searchQuery = query);
                            viewModel.resetExpiredPagination(
                              search: query,
                              range: _selectedRange,
                            );
                          }
                        },
                      );
                    },
                  )
                : Text("EXPIRED MEMBERS", style: GoogleFonts.anton(letterSpacing: 1.5)),
            centerTitle: false,
            bottom: PreferredSize(
              preferredSize: Size.fromHeight(1.h),
              child: Divider(height: 1.h, thickness: 1.h, color: Colors.white.withOpacity(0.05)),
            ),
            actions: [
              IconButton(
                icon: Icon(
                  _isSearching ? Icons.close : Icons.search,
                  size: 20.w,
                  color: const Color(0xFFC3F400),
                ),
                onPressed: () {
                  setState(() {
                    _isSearching = !_isSearching;
                    if (!_isSearching) {
                      _searchQuery = '';
                      _searchController.clear();
                      viewModel.resetExpiredPagination(
                        search: '',
                        range: _selectedRange,
                      );
                    }
                  });
                },
              ),
            ],
          ),
          body: Column(
            children: [
              // Filter Chips
              Container(
                height: 44.h,
                color: const Color(0xFF0A0A0A),
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.symmetric(
                    horizontal: 12.w,
                    vertical: 6.h,
                  ),
                  children: [
                    for (final range in _expiryRanges)
                      Padding(
                        padding: EdgeInsets.only(right: 6.w),
                        child: _buildFilterChip(range),
                      ),
                  ],
                ),
              ),

              // Info Banner
              Container(
                color: const Color(0xFF0A0A0A),
                padding: EdgeInsets.fromLTRB(12.w, 4.h, 12.w, 12.h),
                child: Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(12.w),
                  decoration: BoxDecoration(
                    color: const Color(0xFF131313),
                    borderRadius: BorderRadius.circular(4.w),
                    border: Border.all(color: Colors.red.withOpacity(0.2), width: 1),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            color: const Color(0xFFFFA5A5),
                            size: 18.w,
                          ),
                          SizedBox(width: 6.w),
                          Text(
                            'EXPIRED: ${filteredMembers.length}',
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 13.sp,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFFFFA5A5),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 4.h),
                      Text(
                        _selectedRange == null || _selectedRange!.label == 'All'
                            ? "Within 90 days of expiry (after 90 days = inactive)."
                            : "Showing members expired in: ${_selectedRange!.label.toUpperCase()}",
                        style: TextStyle(
                          fontSize: 12.sp,
                          color: const Color(0xFF8E9379),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // List
              Expanded(
                child: viewModel.isLoading
                    ? const Center(
                        child: CircularProgressIndicator(color: Color(0xFFC3F400)),
                      )
                    : filteredMembers.isEmpty
                    ? ExpressiveRefreshIndicator(
                        color: const Color(0xFFC3F400),
                        backgroundColor: const Color(0xFF131313),
                        onRefresh: () async => await viewModel.reloadMembers(),
                        child: ListView(
                          children: [
                            SizedBox(
                              height: MediaQuery.of(context).size.height * 0.5,
                              child: Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.check_circle_outline,
                                      size: 56.w,
                                      color: const Color(0xFF8E9379),
                                    ),
                                    SizedBox(height: 12.h),
                                    Text(
                                      'No expired members',
                                      style: TextStyle(
                                        fontSize: 14.sp,
                                        color: const Color(0xFF8E9379),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    : ExpressiveRefreshIndicator(
                        color: const Color(0xFFC3F400),
                        backgroundColor: const Color(0xFF131313),
                        onRefresh: () async {
                          await viewModel.reloadMembers();
                          viewModel.resetExpiredPagination(
                            search: _searchQuery,
                            range: _selectedRange,
                          );
                        },
                        child: ValueListenableBuilder<Set<String>>(
                          valueListenable: _expandedIds,
                          builder: (context, expandedIds, child) {
                            final displayedMembers = viewModel.displayedExpiredMembers;

                            return ListView.builder(
                              addAutomaticKeepAlives: false,
                              addRepaintBoundaries: true,
                              cacheExtent: 1000.0,
                              padding: EdgeInsets.fromLTRB(12.w, 0, 12.w, 80.h),
                              itemCount: displayedMembers.length + (viewModel.hasMoreExpiredMembers ? 1 : 0),
                              itemBuilder: (context, index) {
                                if (index == displayedMembers.length) {
                                  if (viewModel.hasMoreExpiredMembers) {
                                    WidgetsBinding.instance.addPostFrameCallback((_) {
                                      viewModel.loadNextExpiredPage(
                                        search: _searchQuery,
                                        range: _selectedRange,
                                      );
                                    });
                                    return Padding(
                                      padding: EdgeInsets.all(16.w),
                                      child: const Center(
                                        child: CircularProgressIndicator(color: Color(0xFFC3F400)),
                                      ),
                                    );
                                  }
                                  return const SizedBox.shrink();
                                }
                                return RepaintBoundary(
                                  child: _buildMemberCard(
                                    displayedMembers[index],
                                    expandedIds,
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class ExpiryRange {
  const ExpiryRange(this.label, this.minDays, this.maxDays);

  final String label;
  final int maxDays;
  final int minDays;

  @override
  bool operator ==(Object other) =>
      other is ExpiryRange &&
      label == other.label &&
      minDays == other.minDays &&
      maxDays == other.maxDays;

  @override
  int get hashCode => Object.hash(label, minDays, maxDays);

  bool includes(int daysExpired) {
    return daysExpired >= minDays && daysExpired <= maxDays;
  }
}
