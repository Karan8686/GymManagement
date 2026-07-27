import 'package:classes/views/paginated_analytics_page.dart';
import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../features/members/data/member_supabase_repository.dart';
import '../features/members/domain/member.dart';
import '../features/members/domain/member_repository.dart';
import '../features/members/domain/membership_history.dart';
import '../models/member.dart';
import '../utils/logger.dart';

class MemberViewModel extends ChangeNotifier {
  late final MemberRepository _repository;

  MemberViewModel({MemberRepository? repository}) {
    _repository = repository ?? MemberSupabaseRepository(Supabase.instance.client);
  }

  List<Member> _members = [];
  List<Member> _filteredMembers = [];
  List<Member> _analyticsPagePaginatedMembers = [];
  String _searchQuery = '';
  bool _isInitialized = false;
  bool _isLoading = false;
  String? _error;
  List<String> _columns = [
    'Sr_No',
    'Name',
    'Phone_No',
    'Start_Date',
    'Due_Date',
    'Payment_Date',
    'Weight_Month',
    'Image'
  ];
  bool _hasMoreAnalyticsPageMembers = true;
  int _analyticsPageIndex = 0;

  // Pagination state
  static const int _pageSize = 50;
  final List<Member> _displayedHomeMembers = [];
  final List<Member> _displayedExpiredMembers = [];
  final List<Member> _displayedInactiveMembers = [];
  int _homePageIndex = 0;
  int _expiredPageIndex = 0;
  int _inactivePageIndex = 0;
  bool _hasMoreHomeMembers = true;
  bool _hasMoreExpiredMembers = true;
  bool _hasMoreInactiveMembers = true;

  // Getters
  List<Member> get members => _members;
  List<Member> get filteredMembers => _filteredMembers;
  List<Member> get analyticsPagePaginatedMembers =>
      _analyticsPagePaginatedMembers;
  bool get hasMoreAnalyticsPageMembers => _hasMoreAnalyticsPageMembers;
  bool get isInitialized => _isInitialized;
  bool get isLoading => _isLoading;
  bool get hasData => _members.isNotEmpty;
  String? get error => _error;
  List<String> get columns => _columns;
  bool get isUploadComplete => _isInitialized;

  // Pagination getters
  List<Member> get displayedHomeMembers => _displayedHomeMembers;
  List<Member> get displayedExpiredMembers => _displayedExpiredMembers;
  List<Member> get displayedInactiveMembers => _displayedInactiveMembers;
  bool get hasMoreHomeMembers => _hasMoreHomeMembers;
  bool get hasMoreExpiredMembers => _hasMoreExpiredMembers;
  bool get hasMoreInactiveMembers => _hasMoreInactiveMembers;

  // Cache sorted list to avoid O(N log N) sorting on every build frame
  List<Member>? _cachedSortedMembers;

  List<Member> get sortedMembers {
    if (_cachedSortedMembers != null) return _cachedSortedMembers!;
    final now = DateTime.now();
    final list = List<Member>.from(_filteredMembers);
    list.sort((a, b) {
      final aDays = a.membershipExpiryDate?.difference(now).inDays ?? -999999;
      final bDays = b.membershipExpiryDate?.difference(now).inDays ?? -999999;
      return bDays.compareTo(aDays);
    });
    _cachedSortedMembers = list;
    return list;
  }

  void _invalidateSortCache() {
    _cachedSortedMembers = null;
  }

  // Pagination loading guards
  bool _isLoadingHomeNextPage = false;
  bool _isLoadingExpiredNextPage = false;
  bool _isLoadingInactiveNextPage = false;

  // ✅ Inactive (90+ days)
  List<Member> get inactiveMembers {
    final now = DateTime.now();
    return _members.where((member) {
      if (member.membershipExpiryDate == null) return false;
      return now.difference(member.membershipExpiryDate!).inDays >= 90;
    }).toList()..sort((a, b) {
      final now = DateTime.now();
      final aDays = now.difference(a.membershipExpiryDate!).inDays;
      final bDays = now.difference(b.membershipExpiryDate!).inDays;
      return bDays.compareTo(aDays);
    });
  }

  List<Member> filteredInactiveMembers(String query) {
    if (query.isEmpty) return inactiveMembers;
    final q = query.toLowerCase();
    return inactiveMembers
        .where(
          (member) =>
              member.name.toLowerCase().contains(q) ||
              member.contactNumber.contains(q),
        )
        .toList();
  }

  // ✅ Expired members (1–90 days)
  List<Member> getExpiredMembers({required String search, ExpiryRange? range}) {
    final now = DateTime.now();

    var list = _members.where((m) {
      final expiry = m.membershipExpiryDate;
      if (expiry == null) return false;
      final days = now.difference(expiry).inDays;
      return days > 0 && days <= 90;
    }).toList();

    if (search.isNotEmpty) {
      final q = search.toLowerCase();
      list = list
          .where(
            (m) =>
                m.name.toLowerCase().contains(q) || m.contactNumber.contains(q),
          )
          .toList();
    }

    if (range != null && range.label != 'All') {
      list = list.where((m) {
        final days = now.difference(m.membershipExpiryDate!).inDays;
        return range.includes(days);
      }).toList();
    }

    list.sort((a, b) {
      final aDays = now.difference(a.membershipExpiryDate!).inDays;
      final bDays = now.difference(b.membershipExpiryDate!).inDays;
      return bDays.compareTo(aDays);
    });

    return list;
  }

  // ✅ Initialize with Supabase backend
  Future<void> initialize() async {
    if (_isInitialized) return;

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      await _loadMembers();
      _isInitialized = true;
      _error = null;
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> _loadMembers() async {
    final result = await _repository.fetchAllMembers();
    result.when(
      success: (models) {
        _members = models.map((m) => Member.fromModel(m)).toList();
        _applyFilters(notify: false);
        resetHomePagination();
        resetExpiredPagination(search: '');
        resetInactivePagination('');
      },
      failure: (failure) {
        throw Exception(failure.message);
      },
    );
  }

  // Pagination methods
  void loadNextHomePage() {
    if (_isLoadingHomeNextPage) return;
    _isLoadingHomeNextPage = true;

    try {
      final sortedList = sortedMembers;
      final start = _homePageIndex * _pageSize;

      if (start >= sortedList.length) {
        _hasMoreHomeMembers = false;
        notifyListeners();
        return;
      }

      final end = (start + _pageSize).clamp(0, sortedList.length);
      _displayedHomeMembers.addAll(sortedList.sublist(start, end));
      _homePageIndex++;

      if (end >= sortedList.length) {
        _hasMoreHomeMembers = false;
      }

      notifyListeners();
    } finally {
      _isLoadingHomeNextPage = false;
    }
  }

  void loadNextExpiredPage({required String search, ExpiryRange? range}) {
    if (_isLoadingExpiredNextPage) return;
    _isLoadingExpiredNextPage = true;

    try {
      final expiredList = getExpiredMembers(search: search, range: range);
      final start = _expiredPageIndex * _pageSize;

      if (start >= expiredList.length) {
        _hasMoreExpiredMembers = false;
        notifyListeners();
        return;
      }

      final end = (start + _pageSize).clamp(0, expiredList.length);
      _displayedExpiredMembers.addAll(expiredList.sublist(start, end));
      _expiredPageIndex++;

      if (end >= expiredList.length) {
        _hasMoreExpiredMembers = false;
      }

      notifyListeners();
    } finally {
      _isLoadingExpiredNextPage = false;
    }
  }

  void loadNextInactivePage(String search) {
    if (_isLoadingInactiveNextPage) return;
    _isLoadingInactiveNextPage = true;

    try {
      final inactiveList = filteredInactiveMembers(search);
      final start = _inactivePageIndex * _pageSize;

      if (start >= inactiveList.length) {
        _hasMoreInactiveMembers = false;
        notifyListeners();
        return;
      }

      final end = (start + _pageSize).clamp(0, inactiveList.length);
      _displayedInactiveMembers.addAll(inactiveList.sublist(start, end));
      _inactivePageIndex++;

      if (end >= inactiveList.length) {
        _hasMoreInactiveMembers = false;
      }

      notifyListeners();
    } finally {
      _isLoadingInactiveNextPage = false;
    }
  }

  void resetHomePagination() {
    _displayedHomeMembers.clear();
    _homePageIndex = 0;
    _hasMoreHomeMembers = true;
    loadNextHomePage();
  }

  void resetExpiredPagination({required String search, ExpiryRange? range}) {
    _displayedExpiredMembers.clear();
    _expiredPageIndex = 0;
    _hasMoreExpiredMembers = true;
    loadNextExpiredPage(search: search, range: range);
  }

  void resetInactivePagination(String search) {
    _displayedInactiveMembers.clear();
    _inactivePageIndex = 0;
    _hasMoreInactiveMembers = true;
    loadNextInactivePage(search);
  }

  Future<void> addMember(Member member) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final srNo = member.data['Sr_No']?.toString().trim() ?? '';
      DateTime? parseDate(dynamic val) {
        if (val == null) return null;
        if (val is DateTime) return val;
        return DateTime.tryParse(val.toString());
      }

      final model = MemberModel(
        id: member.id,
        srNo: srNo,
        name: member.name,
        contactNumber: member.contactNumber,
        membershipFees: member.membershipFees,
        admissionDate: parseDate(member.data['Admission_Date']) ?? member.joiningDate,
        joiningDate: member.joiningDate,
        membershipExpiryDate: member.membershipExpiryDate,
        paymentDate: member.paymentDate,
        imageUrl: member.imageUrl,
        rawData: member.data,
      );

      final result = await _repository.addMember(model);
      result.when(
        success: (createdModel) {
          _members.add(Member.fromModel(createdModel));
          _applyFilters();
          resetHomePagination();
        },
        failure: (f) {
          throw Exception(f.message);
        },
      );
    } catch (e) {
      _error = e.toString();
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> updateMember(Member member) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final srNo = member.data['Sr_No']?.toString().trim() ?? '';
      DateTime? parseDate(dynamic val) {
        if (val == null) return null;
        if (val is DateTime) return val;
        return DateTime.tryParse(val.toString());
      }

      final model = MemberModel(
        id: member.id,
        srNo: srNo,
        name: member.name,
        contactNumber: member.contactNumber,
        membershipFees: member.membershipFees,
        admissionDate: parseDate(member.data['Admission_Date']) ?? member.joiningDate,
        joiningDate: member.joiningDate,
        membershipExpiryDate: member.membershipExpiryDate,
        paymentDate: member.paymentDate,
        imageUrl: member.imageUrl,
        rawData: member.data,
      );

      final result = await _repository.updateMember(model);
      result.when(
        success: (updatedModel) {
          final updatedMember = Member.fromModel(updatedModel);
          final index = _members.indexWhere((m) => m.id == member.id);
          if (index != -1) {
            _members[index] = updatedMember;
          }
          _applyFilters();
          resetHomePagination();
        },
        failure: (f) {
          throw Exception(f.message);
        },
      );
    } catch (e) {
      _error = e.toString();
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<List<MembershipHistoryModel>> fetchMembershipHistory(String memberId) async {
    final result = await _repository.fetchMembershipHistory(memberId);
    return result.dataOrNull ?? [];
  }

  Future<void> deleteMember(String memberId) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final result = await _repository.deleteMember(memberId);
      result.when(
        success: (_) {
          _members.removeWhere((m) => m.id == memberId);
          _applyFilters();
          resetHomePagination();
        },
        failure: (f) {
          throw Exception(f.message);
        },
      );
    } catch (e) {
      _error = e.toString();
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Member? getMemberById(String memberId) {
    return _members.firstWhereOrNull((member) => member.id == memberId);
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    _applyFilters(notify: false);
    resetHomePagination();
  }

  void _applyFilters({bool notify = true}) {
    _invalidateSortCache();
    if (_searchQuery.isEmpty) {
      _filteredMembers = List.from(_members);
    } else {
      final query = _searchQuery.toLowerCase();
      _filteredMembers = _members
          .where(
            (member) =>
                member.name.toLowerCase().contains(query) ||
                member.contactNumber.toLowerCase().contains(query),
          )
          .toList();
    }
    if (notify) notifyListeners();
  }

  Future<void> reloadMembers() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      await _loadMembers();
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  int getTotalMembers() => _members.length;

  void clearError() {
    _error = null;
    notifyListeners();
  }

  void clearFilters() {
    _searchQuery = '';
    _applyFilters();
  }
}
