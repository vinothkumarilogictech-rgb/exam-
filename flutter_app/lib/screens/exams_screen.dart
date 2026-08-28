import 'package:flutter/material.dart';
import '../app_theme.dart';
import '../models.dart';
import '../services/dio_client.dart';
import '../widgets/common.dart';

class ExamsScreen extends StatefulWidget {
  final int initialIndex;
  const ExamsScreen({super.key, this.initialIndex = 0});
  @override
  State<ExamsScreen> createState() => _ExamsScreenState();
}

class _ExamsScreenState extends State<ExamsScreen>
    with SingleTickerProviderStateMixin {
  final api = DioClient();
  late Future<List<ExamTypeItem>> examTypes;
  late Future<List<ExamSession>> sessions;
  late Future<List<Candidate>> candidates;
  TabController? _tabController;

  TabController get tabController {
    return _tabController ??= TabController(length: 2, vsync: this, initialIndex: widget.initialIndex)
      ..addListener(() {
        if (mounted) setState(() {});
      });
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this, initialIndex: widget.initialIndex)
      ..addListener(() {
        if (mounted) setState(() {});
      });
    reload();
  }

  @override
  void dispose() {
    _tabController?.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _branchesList = [];
  List<Map<String, dynamic>> _examTypesList = [];

  void reload() {
    examTypes = loadExamTypes();
    sessions = loadSessions();
    candidates = loadCandidates();
    _loadLookups();
    setState(() {});
  }

  Future<void> _loadLookups() async {
    try {
      final br = await api.branches();
      _branchesList = (br.data['data'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final et = await api.examTypes();
      _examTypesList = (et.data['data'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (_) {}
  }

  Future<List<ExamTypeItem>> loadExamTypes() async {
    final r = await api.examTypes();
    return (r.data['data'] as List? ?? const [])
        .map((x) => ExamTypeItem.fromMap(Map<String, dynamic>.from(x)))
        .toList();
  }

  Future<List<ExamSession>> loadSessions() async {
    final r = await api.sessions();
    return (r.data['data'] as List? ?? const [])
        .map((x) => ExamSession.fromMap(Map<String, dynamic>.from(x)))
        .toList();
  }

  Future<List<Candidate>> loadCandidates() async {
    final r = await api.candidates();
    return (r.data['data'] as List? ?? const [])
        .map((x) => Candidate.fromMap(Map<String, dynamic>.from(x)))
        .toList();
  }

  // ================================================================
  // HELPER WIDGETS FOR DIALOGS
  // ================================================================

  Widget _label(String text) => Text(
        text,
        style: const TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 13,
          color: Color(0xFF4B5563),
        ),
      );

  Widget _field(
    TextEditingController ctrl,
    String hint, {
    IconData? icon,
    TextInputType? keyboardType,
  }) =>
      TextField(
        controller: ctrl,
        keyboardType: keyboardType,
        decoration: InputDecoration(
          hintText: hint,
          prefixIcon: icon != null ? Icon(icon, size: 20) : null,
          filled: true,
          fillColor: const Color(0xFFF9FAFB),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        ),
      );

  Widget _dropdown<T>({
    required T? value,
    required String hint,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
  }) =>
      Container(
        decoration: BoxDecoration(
          color: const Color(0xFFF9FAFB),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE5E7EB)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<T>(
            isExpanded: true,
            value: value,
            hint: Text(
              hint,
              style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 14),
            ),
            dropdownColor: Colors.white,
            borderRadius: BorderRadius.circular(16),
            icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xFF6B7280)),
            items: items,
            onChanged: onChanged,
          ),
        ),
      );

  // ================================================================
  // ADD CANDIDATE DIALOG
  // ================================================================

  Future<void> _showAddCandidateDialog() async {
    if (_branchesList.isEmpty || _examTypesList.isEmpty) {
      await _loadLookups();
    }

    // Fallback if still empty
    List<Map<String, dynamic>> branchesList = List.from(_branchesList);
    List<Map<String, dynamic>> examTypesList = List.from(_examTypesList);

    if (branchesList.isEmpty) {
      try {
        final br = await api.branches();
        branchesList = (br.data['data'] as List? ?? [])
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _branchesList = branchesList;
      } catch (_) {}
    }

    if (examTypesList.isEmpty) {
      try {
        final et = await api.examTypes();
        examTypesList = (et.data['data'] as List? ?? [])
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _examTypesList = examTypesList;
      } catch (_) {}
    }

    int? selectedBranchId = branchesList.isNotEmpty ? branchesList.first['id'] : null;
    int? selectedExamTypeId = examTypesList.isNotEmpty ? examTypesList.first['id'] : null;

    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final regNumCtrl = TextEditingController();
    final dateCtrl = TextEditingController(
      text: DateTime.now().toIso8601String().split('T').first,
    );

    if (!mounted) return;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: EdgeInsets.fromLTRB(
              24, 16, 24, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey[300],
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF059669), Color(0xFF047857)],
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(Icons.person_add_rounded,
                          color: Colors.white, size: 22),
                    ),
                    const SizedBox(width: 12),
                    const Text('Add Candidate',
                        style: TextStyle(
                            fontSize: 20, fontWeight: FontWeight.w900)),
                  ],
                ),
                const SizedBox(height: 20),
                _label('Full Name *'),
                const SizedBox(height: 6),
                _field(nameCtrl, 'Enter candidate name',
                    icon: Icons.person_outline_rounded),
                const SizedBox(height: 14),
                _label('Register Number'),
                const SizedBox(height: 6),
                _field(regNumCtrl, 'Register number',
                    icon: Icons.badge_outlined),
                const SizedBox(height: 14),
                _label('Branch'),
                const SizedBox(height: 6),
                _dropdown<int>(
                  value: selectedBranchId,
                  hint: 'Select branch',
                  items: branchesList
                      .map((b) => DropdownMenuItem<int>(
                            value: b['id'],
                            child: Row(
                              children: [
                                const Icon(Icons.business_rounded, size: 18, color: Color(0xFF6B7280)),
                                const SizedBox(width: 8),
                                Text('${b['branch_name'] ?? ''}'),
                              ],
                            ),
                          ))
                      .toList(),
                  onChanged: (val) =>
                      setSheetState(() => selectedBranchId = val),
                ),
                const SizedBox(height: 14),
                _label('Exam Type'),
                const SizedBox(height: 6),
                _dropdown<int>(
                  value: selectedExamTypeId,
                  hint: 'Select exam type',
                  items: examTypesList
                      .map((e) => DropdownMenuItem<int>(
                            value: e['id'],
                            child: Row(
                              children: [
                                const Icon(Icons.school_rounded, size: 18, color: Color(0xFF6B7280)),
                                const SizedBox(width: 8),
                                Text('${e['name'] ?? ''}'),
                              ],
                            ),
                          ))
                      .toList(),
                  onChanged: (val) =>
                      setSheetState(() => selectedExamTypeId = val),
                ),
                const SizedBox(height: 14),
                _label('Exam Date'),
                const SizedBox(height: 6),
                TextField(
                  controller: dateCtrl,
                  readOnly: true,
                  decoration: InputDecoration(
                    hintText: 'Select date',
                    suffixIcon: const Icon(Icons.calendar_today_rounded),
                    filled: true,
                    fillColor: const Color(0xFFF9FAFB),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide:
                            const BorderSide(color: Color(0xFFE5E7EB))),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide:
                            const BorderSide(color: Color(0xFFE5E7EB))),
                  ),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: DateTime.now(),
                      firstDate:
                          DateTime.now().subtract(const Duration(days: 30)),
                      lastDate:
                          DateTime.now().add(const Duration(days: 365)),
                    );
                    if (picked != null) {
                      dateCtrl.text =
                          '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
                    }
                  },
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF059669),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                    ),
                    onPressed: () async {
                      if (nameCtrl.text.trim().isEmpty) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                            content: Text('Candidate name is required')));
                        return;
                      }
                      try {
                        await api.createCandidate({
                          'name': nameCtrl.text.trim(),
                          'email': emailCtrl.text.trim(),
                          'phone': phoneCtrl.text.trim(),
                          'register_number': regNumCtrl.text.trim(),
                          'branch_id': selectedBranchId,
                          'exam_type_id': selectedExamTypeId,
                          'exam_date': dateCtrl.text,
                        });
                        if (ctx.mounted) {
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Candidate added!'),
                                  backgroundColor: AppColors.green));
                          reload();
                        }
                      } catch (e) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(content: Text('Error: $e')));
                        }
                      }
                    },
                    child: const Text('Add Candidate',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ================================================================
  // ADD SESSION DIALOG
  // ================================================================

  Future<void> _showAddSessionDialog() async {
    if (_branchesList.isEmpty || _examTypesList.isEmpty) {
      await _loadLookups();
    }

    List<Map<String, dynamic>> branchesList = List.from(_branchesList);
    List<Map<String, dynamic>> examTypesList = List.from(_examTypesList);

    if (branchesList.isEmpty) {
      try {
        final br = await api.branches();
        branchesList = (br.data['data'] as List? ?? [])
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _branchesList = branchesList;
      } catch (_) {}
    }

    if (examTypesList.isEmpty) {
      try {
        final et = await api.examTypes();
        examTypesList = (et.data['data'] as List? ?? [])
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _examTypesList = examTypesList;
      } catch (_) {}
    }

    int? selectedBranchId = branchesList.isNotEmpty ? branchesList.first['id'] : null;
    int? selectedExamTypeId = examTypesList.isNotEmpty ? examTypesList.first['id'] : null;
    final dateCtrl = TextEditingController(
      text: DateTime.now().toIso8601String().split('T').first,
    );
    final startCtrl = TextEditingController(text: '09:00');
    final endCtrl = TextEditingController(text: '12:00');
    final feeCtrl = TextEditingController(text: '0');
    final capacityCtrl = TextEditingController(text: '10');

    if (!mounted) return;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: EdgeInsets.fromLTRB(
              24, 16, 24, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey[300],
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF6D28D9), Color(0xFF4C1D95)],
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(Icons.note_add_rounded,
                          color: Colors.white, size: 22),
                    ),
                    const SizedBox(width: 12),
                    const Text('Add Exam Session',
                        style: TextStyle(
                            fontSize: 20, fontWeight: FontWeight.w900)),
                  ],
                ),
                const SizedBox(height: 20),

                // Branch
                _label('Branch'),
                const SizedBox(height: 6),
                _dropdown<int>(
                  value: selectedBranchId,
                  hint: 'Select branch',
                  items: branchesList
                      .map((b) => DropdownMenuItem<int>(
                            value: b['id'],
                            child: Row(
                              children: [
                                const Icon(Icons.business_rounded, size: 18, color: Color(0xFF6B7280)),
                                const SizedBox(width: 8),
                                Text('${b['branch_name'] ?? ''}', overflow: TextOverflow.ellipsis),
                              ],
                            ),
                          ))
                      .toList(),
                  onChanged: (val) =>
                      setSheetState(() => selectedBranchId = val),
                ),

                const SizedBox(height: 14),

                // Exam Type
                _label('Exam Type'),
                const SizedBox(height: 6),
                _dropdown<int>(
                  value: selectedExamTypeId,
                  hint: 'Select exam type',
                  items: examTypesList
                      .map((e) => DropdownMenuItem<int>(
                            value: e['id'],
                            child: Row(
                              children: [
                                const Icon(Icons.school_rounded, size: 18, color: Color(0xFF6B7280)),
                                const SizedBox(width: 8),
                                Text('${e['name'] ?? ''}', overflow: TextOverflow.ellipsis),
                              ],
                            ),
                          ))
                      .toList(),
                  onChanged: (val) =>
                      setSheetState(() => selectedExamTypeId = val),
                ),

                const SizedBox(height: 14),
                _label('Exam Date'),
                const SizedBox(height: 6),
                TextField(
                  controller: dateCtrl,
                  readOnly: true,
                  decoration: InputDecoration(
                    hintText: 'Select date',
                    suffixIcon: const Icon(Icons.calendar_today_rounded),
                    filled: true,
                    fillColor: const Color(0xFFF9FAFB),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide:
                            const BorderSide(color: Color(0xFFE5E7EB))),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide:
                            const BorderSide(color: Color(0xFFE5E7EB))),
                  ),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: DateTime.now(),
                      firstDate: DateTime.now(),
                      lastDate:
                          DateTime.now().add(const Duration(days: 365)),
                    );
                    if (picked != null) {
                      dateCtrl.text =
                          '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
                    }
                  },
                ),

                const SizedBox(height: 14),
                Row(children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _label('Start Time'),
                        const SizedBox(height: 6),
                        _field(startCtrl, 'HH:MM'),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _label('End Time'),
                        const SizedBox(height: 6),
                        _field(endCtrl, 'HH:MM'),
                      ],
                    ),
                  ),
                ]),

                const SizedBox(height: 14),
                Row(children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _label('Fee'),
                        const SizedBox(height: 6),
                        _field(feeCtrl, '0.00',
                            keyboardType: TextInputType.number),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _label('Seats'),
                        const SizedBox(height: 6),
                        _field(capacityCtrl, '0',
                            keyboardType: TextInputType.number),
                      ],
                    ),
                  ),
                ]),

                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                    ),
                    onPressed: () async {
                      if (dateCtrl.text.isEmpty ||
                          selectedBranchId == null ||
                          selectedExamTypeId == null) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                            content: Text('Fill all required fields')));
                        return;
                      }
                      try {
                        // Auto-create or find existing branch-exam mapping
                        int? mappingId;
                        try {
                          final mapResp = await api.createBranchMapping({
                            'branch_id': selectedBranchId,
                            'exam_type_id': selectedExamTypeId,
                          });
                          mappingId = mapResp.data['data']?['id'];
                        } catch (_) {
                          // Mapping may already exist — find it
                          final existing = await api.branchMappings(
                              branchId: selectedBranchId);
                          final list =
                              existing.data['data'] as List? ?? [];
                          for (final m in list) {
                            if (m['exam_type_id'] == selectedExamTypeId) {
                              mappingId = m['id'];
                              break;
                            }
                          }
                        }
                        if (mappingId == null) {
                          if (ctx.mounted) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                                const SnackBar(
                                    content: Text(
                                        'Could not resolve branch-exam mapping')));
                          }
                          return;
                        }
                        await api.createSession({
                          'branch_exam_id': mappingId,
                          'exam_date': dateCtrl.text,
                          'start_time': startCtrl.text,
                          'end_time': endCtrl.text,
                          'fee': double.tryParse(feeCtrl.text) ?? 0,
                          'seat_capacity':
                              int.tryParse(capacityCtrl.text) ?? 0,
                        });
                        if (ctx.mounted) {
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Session created!'),
                                  backgroundColor: AppColors.green));
                          reload();
                        }
                      } catch (e) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(content: Text('Error: $e')));
                        }
                      }
                    },
                    child: const Text('Create Session',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ================================================================
  // BUILD
  // ================================================================

  Future<void> _showAddExamTypeDialog() async {
    final nameCtrl = TextEditingController();
    final langCtrl = TextEditingController(text: 'English');
    final descCtrl = TextEditingController();

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: EdgeInsets.fromLTRB(
          24,
          16,
          24,
          MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF6D28D9), Color(0xFF4C1D95)],
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.school_rounded, color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'Add New Exam Type',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              _label('Exam Name *'),
              const SizedBox(height: 6),
              _field(nameCtrl, 'e.g. CELPIP, IELTS, TOEFL, PTE, GRE', icon: Icons.badge_outlined),
              const SizedBox(height: 14),
              _label('Language *'),
              const SizedBox(height: 6),
              _field(langCtrl, 'e.g. English, French, German', icon: Icons.language_rounded),
              const SizedBox(height: 14),
              _label('Description'),
              const SizedBox(height: 6),
              _field(descCtrl, 'Exam description or notes', icon: Icons.description_outlined),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  onPressed: () async {
                    if (nameCtrl.text.trim().isEmpty) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        const SnackBar(content: Text('Exam name is required')),
                      );
                      return;
                    }
                    try {
                      await api.createExamType({
                        'name': nameCtrl.text.trim(),
                        'language': langCtrl.text.trim().isEmpty ? 'English' : langCtrl.text.trim(),
                        'description': descCtrl.text.trim(),
                        'status': 'Active',
                      });
                      if (ctx.mounted) {
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Exam type added successfully!'),
                            backgroundColor: AppColors.green,
                          ),
                        );
                        reload();
                      }
                    } catch (e) {
                      if (ctx.mounted) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(content: Text('Error: $e')),
                        );
                      }
                    }
                  },
                  child: const Text('Add Exam Type', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = tabController;
    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: const Text('Exam Management',
            style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
              onPressed: reload,
              icon: const Icon(Icons.refresh_rounded)),
        ],
        bottom: TabBar(
          controller: controller,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          tabs: const [
            Tab(text: 'Exam'),
            Tab(text: 'Candidates'),
          ],
        ),
      ),
      body: TabBarView(
        controller: controller,
        children: [
          // ======================================
          // EXAM TAB
          // ======================================
          FutureBuilder<List<ExamTypeItem>>(
            future: examTypes,
            builder: (c, s) {
              if (s.connectionState != ConnectionState.done) {
                return const LoadingView();
              }
              if (s.hasError) {
                return ErrorView(
                    message: '${s.error}', onRetry: reload);
              }
              final types = s.requireData;
              if (types.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.school_outlined,
                          size: 56, color: Colors.grey[300]),
                      const SizedBox(height: 12),
                      Text('No exams registered',
                          style: TextStyle(
                              color: Colors.grey[500],
                              fontWeight: FontWeight.w700)),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _showAddExamTypeDialog,
                        icon: const Icon(Icons.add),
                        label: const Text('Add Exam Type'),
                        style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary),
                      ),
                    ],
                  ),
                );
              }
              return ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: types.length,
                itemBuilder: (c, i) =>
                    _ExamTypeCard(
                      examType: types[i],
                    ),
              );
            },
          ),

          // ======================================
          // CANDIDATES TAB
          // ======================================
          FutureBuilder<List<Candidate>>(
            future: candidates,
            builder: (c, s) {
              if (s.connectionState != ConnectionState.done) {
                return const LoadingView();
              }
              if (s.hasError) {
                return ErrorView(
                    message: '${s.error}', onRetry: reload);
              }
              final rows = s.requireData;
              if (rows.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.people_outline_rounded,
                          size: 56, color: Colors.grey[300]),
                      const SizedBox(height: 12),
                      Text('No candidates',
                          style: TextStyle(
                              color: Colors.grey[500],
                              fontWeight: FontWeight.w700)),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _showAddCandidateDialog,
                        icon: const Icon(Icons.add),
                        label: const Text('Add Candidate'),
                        style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF059669)),
                      ),
                    ],
                  ),
                );
              }
              return ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: rows.length,
                itemBuilder: (c, i) =>
                    _CandidateCard(candidate: rows[i]),
              );
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: controller.index == 1
            ? const Color(0xFF059669)
            : AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: controller.index == 1
            ? _showAddCandidateDialog
            : _showAddExamTypeDialog,
        child: const Icon(Icons.add),
      ),
    );
  }
}

// ================================================================
// EXAM TYPE CARD
// ================================================================

class _ExamTypeCard extends StatelessWidget {
  final ExamTypeItem examType;

  const _ExamTypeCard({
    required this.examType,
  });

  @override
  Widget build(BuildContext context) {
    final isActive = examType.status.toLowerCase() == 'active';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(color: Color(0x0D000000), blurRadius: 12, offset: Offset(0, 4)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(
                color: isActive ? AppColors.primary : Colors.grey,
                width: 5,
              ),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: const Color(0xFFEDE9FE),
                child: Text(
                  examType.name.isNotEmpty ? examType.name[0].toUpperCase() : 'E',
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      examType.name,
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16.5),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${examType.language} • ${examType.description.isNotEmpty ? examType.description : "Exam"}',
                      style: const TextStyle(color: Color(0xFF6B7280), fontSize: 13),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: isActive ? const Color(0xFFDCFCE7) : const Color(0xFFFEE2E2),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  examType.status,
                  style: TextStyle(
                    color: isActive ? AppColors.green : const Color(0xFFDC2626),
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ================================================================
// CANDIDATE CARD
// ================================================================

class _CandidateCard extends StatelessWidget {
  final Candidate candidate;
  const _CandidateCard({required this.candidate});

  Color _statusColor(String s) {
    switch (s.toLowerCase()) {
      case 'registered': return AppColors.blue;
      case 'scheduled': return AppColors.primary;
      case 'completed': return AppColors.green;
      case 'cancelled': return AppColors.red;
      default: return AppColors.orange;
    }
  }

  Color _statusBg(String s) {
    switch (s.toLowerCase()) {
      case 'registered': return const Color(0xFFDBEAFE);
      case 'scheduled': return const Color(0xFFEDE9FE);
      case 'completed': return const Color(0xFFDCFCE7);
      case 'cancelled': return const Color(0xFFFFE4E6);
      default: return const Color(0xFFFEF3C7);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(color: Color(0x0D000000), blurRadius: 12, offset: Offset(0, 4)),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: const Color(0xFFEDE9FE),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Center(
              child: Text(
                candidate.name.isNotEmpty
                    ? candidate.name[0].toUpperCase()
                    : '?',
                style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: AppColors.primary),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(candidate.name,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 14.5),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 3),
                if (candidate.examType.isNotEmpty)
                  Text(candidate.examType,
                      style: const TextStyle(
                          color: Color(0xFF4B5563), fontSize: 12)),
                const SizedBox(height: 2),
                Text(
                  [
                    if (candidate.registerNumber.isNotEmpty)
                      candidate.registerNumber,
                    if (candidate.branch.isNotEmpty) candidate.branch,
                    if (candidate.date.isNotEmpty) candidate.date,
                  ].join(' • '),
                  style: TextStyle(color: Colors.grey[500], fontSize: 11),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: _statusBg(candidate.status),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              candidate.status,
              style: TextStyle(
                color: _statusColor(candidate.status),
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
