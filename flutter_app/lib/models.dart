class DashboardStats {
  final int totalBranches, todayExams, todayCandidates, tomorrowCandidates, totalAttendedCandidates;
  final String today, tomorrow;
  DashboardStats({
    required this.totalBranches,
    required this.todayExams,
    required this.todayCandidates,
    required this.tomorrowCandidates,
    required this.totalAttendedCandidates,
    required this.today,
    required this.tomorrow,
  });
  factory DashboardStats.fromMap(Map<String, dynamic> m) => DashboardStats(
    totalBranches: int.tryParse('${m['total_branches'] ?? 0}') ?? 0,
    todayExams: int.tryParse('${m['today_exams'] ?? 0}') ?? 0,
    todayCandidates: int.tryParse('${m['today_candidates'] ?? 0}') ?? 0,
    tomorrowCandidates: int.tryParse('${m['tomorrow_candidates'] ?? 0}') ?? 0,
    totalAttendedCandidates: int.tryParse('${m['total_attended_candidates'] ?? 0}') ?? 0,
    today: '${m['today'] ?? ''}',
    tomorrow: '${m['tomorrow'] ?? ''}',
  );
}

class DashboardBranch {
  final int id, todayExams, todayCandidates, tomorrowCandidates, totalScheduled;
  final String name, status;
  DashboardBranch({
    required this.id,
    required this.name,
    required this.status,
    required this.todayExams,
    required this.todayCandidates,
    required this.tomorrowCandidates,
    required this.totalScheduled,
  });
  factory DashboardBranch.fromMap(Map<String, dynamic> m) => DashboardBranch(
    id: m['id'] ?? 0,
    name: '${m['name'] ?? ''}',
    status: '${m['status'] ?? ''}',
    todayExams: int.tryParse('${m['today_exams'] ?? 0}') ?? 0,
    todayCandidates: int.tryParse('${m['today_candidates'] ?? 0}') ?? 0,
    tomorrowCandidates: int.tryParse('${m['tomorrow_candidates'] ?? 0}') ?? 0,
    totalScheduled: int.tryParse('${m['total_scheduled'] ?? 0}') ?? 0,
  );
}

class DashboardExam {
  final String branchName, examTypeName, date, startTime, endTime, status;
  final int candidateCount;
  DashboardExam({required this.branchName, required this.examTypeName, required this.date, required this.startTime, required this.endTime, required this.status, required this.candidateCount});
  factory DashboardExam.fromMap(Map<String, dynamic> m) => DashboardExam(
    branchName: '${m['branch_name'] ?? ''}',
    examTypeName: '${m['exam_type_name'] ?? ''}',
    date: '${m['date'] ?? ''}',
    startTime: '${m['start_time'] ?? ''}',
    endTime: '${m['end_time'] ?? ''}',
    status: '${m['status'] ?? ''}',
    candidateCount: int.tryParse('${m['candidate_count'] ?? 0}') ?? 0,
  );
}

class TomorrowBranchCandidates {
  final String branchName;
  final int candidateCount;
  final Map<String, dynamic> examBreakdown;
  TomorrowBranchCandidates({required this.branchName, required this.candidateCount, required this.examBreakdown});
  factory TomorrowBranchCandidates.fromMap(Map<String, dynamic> m) => TomorrowBranchCandidates(
    branchName: '${m['branch_name'] ?? ''}',
    candidateCount: int.tryParse('${m['candidate_count'] ?? 0}') ?? 0,
    examBreakdown: Map<String, dynamic>.from(m['exam_breakdown'] ?? {}),
  );
}

class AttendedCandidate {
  final int attemptId, candidateId, attemptNumber;
  final String candidateName, registerNumber, examTypeName, branchName, attendedDate, result, remarks;
  AttendedCandidate({required this.attemptId, required this.candidateId, required this.attemptNumber, required this.candidateName, required this.registerNumber, required this.examTypeName, required this.branchName, required this.attendedDate, required this.result, required this.remarks});
  factory AttendedCandidate.fromMap(Map<String, dynamic> m) => AttendedCandidate(
    attemptId: m['attempt_id'] ?? 0,
    candidateId: m['candidate_id'] ?? 0,
    attemptNumber: m['attempt_number'] ?? 1,
    candidateName: '${m['candidate_name'] ?? ''}',
    registerNumber: '${m['register_number'] ?? ''}',
    examTypeName: '${m['exam_type_name'] ?? ''}',
    branchName: '${m['branch_name'] ?? ''}',
    attendedDate: '${m['attended_date'] ?? ''}',
    result: '${m['result'] ?? ''}',
    remarks: '${m['remarks'] ?? ''}',
  );
}

class Branch {
  final int id; final String name, address, contact, region, status;
  Branch({required this.id, required this.name, required this.address, required this.contact, required this.region, required this.status});
  factory Branch.fromMap(Map<String,dynamic> m)=>Branch(id:m['id']??0,name:'${m['branch_name']??''}',address:'${m['address']??''}',contact:'${m['contact_info']??''}',region:'${m['region']??''}',status:'${m['status']??''}');
}

class ExamSession {
  final int id; final String examType, branch, date, start, end, status; final double fee; final int capacity;
  ExamSession({required this.id,required this.examType,required this.branch,required this.date,required this.start,required this.end,required this.status,required this.fee,required this.capacity});
  factory ExamSession.fromMap(Map<String,dynamic> m)=>ExamSession(id:m['id']??0,examType:'${m['exam_type_name']??''}',branch:'${m['branch_name']??''}',date:'${m['exam_date']??''}',start:'${m['start_time']??''}',end:'${m['end_time']??''}',status:'${m['status']??''}',fee:double.tryParse('${m['fee']??0}')??0,capacity:int.tryParse('${m['seat_capacity']??0}')??0);
}

class Candidate {
  final int id; final String name,email,phone,registerNumber,status,branch,examType,date;
  Candidate({required this.id,required this.name,required this.email,required this.phone,required this.registerNumber,required this.status,required this.branch,required this.examType,required this.date});
  factory Candidate.fromMap(Map<String,dynamic> m)=>Candidate(id:m['id']??0,name:'${m['name']??''}',email:'${m['email']??''}',phone:'${m['phone']??''}',registerNumber:'${m['register_number']??''}',status:'${m['status']??''}',branch:'${m['branch_name']??''}',examType:'${m['exam_type_name']??''}',date:'${m['exam_date']??''}');
}

class Expense {
  final int id;
  final int? categoryId;
  final int? branchId;
  final String category, description, date, branch, paymentMode, status;
  final double amount;

  Expense({
    required this.id,
    this.categoryId,
    this.branchId,
    required this.category,
    required this.description,
    required this.date,
    required this.branch,
    required this.paymentMode,
    required this.status,
    required this.amount,
  });

  factory Expense.fromMap(Map<String, dynamic> m) => Expense(
        id: m['id'] ?? 0,
        categoryId: m['category_id'] is int ? m['category_id'] : int.tryParse('${m['category_id']}'),
        branchId: m['branch_id'] is int ? m['branch_id'] : int.tryParse('${m['branch_id']}'),
        category: '${m['category_name'] ?? m['category'] ?? ''}',
        description: '${m['description'] ?? m['note'] ?? ''}',
        date: '${m['date_incurred'] ?? ''}',
        branch: '${m['branch_name'] ?? ''}',
        paymentMode: '${m['payment_mode'] ?? ''}',
        status: '${m['status'] ?? 'Active'}',
        amount: double.tryParse('${m['amount'] ?? 0}') ?? 0,
      );
}

class ExpenseCategoryItem {
  final int id;
  final String name;
  final String status;
  final String createdAt;

  ExpenseCategoryItem({
    required this.id,
    required this.name,
    required this.status,
    required this.createdAt,
  });

  factory ExpenseCategoryItem.fromMap(Map<String, dynamic> m) => ExpenseCategoryItem(
        id: m['id'] ?? 0,
        name: '${m['name'] ?? ''}',
        status: '${m['status'] ?? 'Active'}',
        createdAt: '${m['created_at'] ?? ''}',
      );
}

class ExamTypeItem {
  final int id;
  final String name;
  final String language;
  final String description;
  final String status;

  ExamTypeItem({
    required this.id,
    required this.name,
    required this.language,
    required this.description,
    required this.status,
  });

  factory ExamTypeItem.fromMap(Map<String, dynamic> m) => ExamTypeItem(
        id: m['id'] ?? 0,
        name: '${m['name'] ?? ''}',
        language: '${m['language'] ?? 'English'}',
        description: '${m['description'] ?? ''}',
        status: '${m['status'] ?? 'Active'}',
      );
}

