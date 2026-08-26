from datetime import datetime
from flask import request, jsonify
from flask import current_app
from sqlalchemy import func, or_

from . import api_bp
from .auth import authenticate, issue_tokens, verify_token, api_token_required
from .serializers import *
from apps.models import (db, Branch, ExamType, BranchExam, ExamSession, Candidate, ExamAttempt,
                         Expense, ExpenseCategory, ExpenseBudget)


def ok(data=None, message=None, status=200):
    payload = {'success': True}
    if data is not None: payload['data'] = data
    if message: payload['message'] = message
    return jsonify(payload), status

def fail(message, status=400, errors=None):
    payload = {'success': False, 'message': message}
    if errors: payload['errors'] = errors
    return jsonify(payload), status

def body():
    return request.get_json(silent=True) or {}

@api_bp.post('/auth/login/')
def login():
    data = body()
    identity = authenticate(data.get('username'), data.get('password'))
    if not identity: return fail('Invalid username or password.', 401)
    tokens = issue_tokens(identity, current_app.config['SECRET_KEY'])
    return ok({'tokens': tokens, 'user': identity})

@api_bp.post('/auth/refresh/')
def refresh():
    token = request.headers.get('Authorization', '')[7:].strip() if request.headers.get('Authorization', '').startswith('Bearer ') else ''
    data = verify_token(token, current_app.config['SECRET_KEY'], 'refresh', 7 * 24 * 60 * 60)
    if not data: return fail('Invalid or expired refresh token.', 401)
    tokens = issue_tokens({'id': data['sub'], 'username': data.get('username', data['sub'])}, current_app.config['SECRET_KEY'])
    return ok({'access': tokens['access']})

@api_bp.get('/auth/me/')
@api_token_required
def me():
    from flask import g
    identity = g.api_identity
    return ok({'id': identity['sub'], 'username': identity.get('username', identity['sub'])})

@api_bp.get('/dashboard/')
@api_token_required
def dashboard():
    branch_id = request.args.get('branch_id', type=int)
    bq = Branch.query
    aq = ExamAttempt.query
    eq = Expense.query.filter(Expense.status == 'Active')
    if branch_id:
        bq = bq.filter(Branch.id == branch_id); aq = aq.filter(ExamAttempt.branch_id == branch_id); eq = eq.filter(Expense.branch_id == branch_id)
    attempts = aq.all()
    expenses = eq.all()
    stats = {
        'total_branches': bq.count(),
        'active_branches': bq.filter(Branch.status == 'Active').count(),
        'scheduled_exams': sum(1 for a in attempts if a.status == 'Scheduled'),
        'completed_exams': sum(1 for a in attempts if a.status == 'Completed'),
        'pending_results': sum(1 for a in attempts if a.status == 'Completed' and a.result == 'Pending'),
        'expense_total': sum(e.amount or 0 for e in expenses),
        'active_expenses': len(expenses),
    }
    return ok({'stats': stats, 'branch_id': branch_id})

# Branches
@api_bp.get('/branches/')
@api_token_required
def branches():
    q = (request.args.get('q') or '').strip(); status = request.args.get('status')
    query = Branch.query
    if q: query = query.filter(or_(Branch.branch_name.ilike(f'%{q}%'), Branch.region.ilike(f'%{q}%'), Branch.address.ilike(f'%{q}%')))
    if status in ('Active','Inactive'): query = query.filter_by(status=status)
    return ok([branch_dict(x) for x in query.order_by(Branch.branch_name.asc()).all()])

@api_bp.post('/branches/')
@api_token_required
def branch_create():
    d = body(); name = (d.get('branch_name') or d.get('name') or '').strip()
    if not name: return fail('Branch name is required.', 422)
    if Branch.query.filter(func.lower(Branch.branch_name) == name.lower()).first(): return fail('Branch already exists.', 409)
    b = Branch(branch_name=name, address=d.get('address'), contact_info=d.get('contact_info'), region=d.get('region'), status=d.get('status') or 'Active')
    db.session.add(b); db.session.commit(); return ok(branch_dict(b), 'Branch created.', 201)

@api_bp.get('/branches/<int:branch_id>/')
@api_token_required
def branch_get(branch_id):
    b = Branch.query.get_or_404(branch_id); return ok(branch_dict(b))

@api_bp.put('/branches/<int:branch_id>/')
@api_token_required
def branch_update(branch_id):
    b = Branch.query.get_or_404(branch_id); d = body()
    if 'branch_name' in d or 'name' in d: b.branch_name = (d.get('branch_name') or d.get('name') or '').strip()
    for f in ('address','contact_info','region','status'):
        if f in d: setattr(b, f, d[f])
    if not b.branch_name: return fail('Branch name is required.', 422)
    db.session.commit(); return ok(branch_dict(b), 'Branch updated.')

@api_bp.delete('/branches/<int:branch_id>/')
@api_token_required
def branch_delete(branch_id):
    b = Branch.query.get_or_404(branch_id); b.status = 'Inactive'; db.session.commit(); return ok(message='Branch deactivated.')

# Exams
@api_bp.get('/exams/types/')
@api_token_required
def exam_types():
    return ok([exam_type_dict(x) for x in ExamType.query.order_by(ExamType.name.asc()).all()])

@api_bp.post('/exams/types/')
@api_token_required
def exam_type_create():
    d=body(); name=(d.get('name') or '').strip(); language=(d.get('language') or '').strip()
    if not name or not language: return fail('Name and language are required.',422)
    x=ExamType(name=name,language=language,description=d.get('description'),status=d.get('status') or 'Active'); db.session.add(x); db.session.commit(); return ok(exam_type_dict(x),'Exam type created.',201)

@api_bp.get('/exams/branch-mappings/')
@api_token_required
def branch_mappings():
    q=BranchExam.query
    branch_id=request.args.get('branch_id',type=int)
    if branch_id: q=q.filter_by(branch_id=branch_id)
    return ok([branch_exam_dict(x) for x in q.order_by(BranchExam.id.desc()).all()])

@api_bp.post('/exams/branch-mappings/')
@api_token_required
def branch_mapping_create():
    d=body(); bid=d.get('branch_id'); eid=d.get('exam_type_id')
    if not bid or not eid: return fail('branch_id and exam_type_id are required.',422)
    if not Branch.query.get(int(bid)) or not ExamType.query.get(int(eid)): return fail('Branch or exam type not found.',404)
    if BranchExam.query.filter_by(branch_id=int(bid),exam_type_id=int(eid)).first(): return fail('Mapping already exists.',409)
    x=BranchExam(branch_id=int(bid),exam_type_id=int(eid),status=d.get('status') or 'Active'); db.session.add(x); db.session.commit(); return ok(branch_exam_dict(x),'Mapping created.',201)

@api_bp.get('/exams/sessions/')
@api_token_required
def exam_sessions():
    q=ExamSession.query
    bid=request.args.get('branch_id',type=int); status=request.args.get('status')
    if bid: q=q.join(BranchExam).filter(BranchExam.branch_id==bid)
    if status: q=q.filter(ExamSession.status==status)
    return ok([session_dict(x) for x in q.order_by(ExamSession.exam_date.asc()).all()])

@api_bp.post('/exams/sessions/')
@api_token_required
def exam_session_create():
    d=body(); required=['branch_exam_id','exam_date','start_time','end_time']
    missing=[x for x in required if not d.get(x)]
    if missing: return fail('Required fields are missing.',422,missing)
    try: exam_date=datetime.strptime(str(d['exam_date']),'%Y-%m-%d').date()
    except ValueError: return fail('exam_date must be YYYY-MM-DD.',422)
    if not BranchExam.query.get(int(d['branch_exam_id'])): return fail('Branch exam mapping not found.',404)
    s=ExamSession(branch_exam_id=int(d['branch_exam_id']),exam_date=exam_date,start_time=d['start_time'],end_time=d['end_time'],fee=float(d.get('fee') or 0),seat_capacity=int(d.get('seat_capacity') or 0),status=d.get('status') or 'Scheduled')
    db.session.add(s); db.session.commit(); return ok(session_dict(s),'Session created.',201)

@api_bp.get('/exams/candidates/')
@api_token_required
def candidates():
    q=Candidate.query; term=(request.args.get('q') or '').strip(); bid=request.args.get('branch_id',type=int)
    if term: q=q.filter(or_(Candidate.name.ilike(f'%{term}%'),Candidate.email.ilike(f'%{term}%'),Candidate.register_number.ilike(f'%{term}%')))
    if bid: q=q.filter(Candidate.branch_id==bid)
    return ok([candidate_dict(x) for x in q.order_by(Candidate.created_at.desc()).all()])

@api_bp.get('/exams/attempts/')
@api_token_required
def attempts():
    q=ExamAttempt.query; bid=request.args.get('branch_id',type=int); status=request.args.get('status')
    if bid: q=q.filter(ExamAttempt.branch_id==bid)
    if status: q=q.filter(ExamAttempt.status==status)
    return ok([attempt_dict(x) for x in q.order_by(ExamAttempt.scheduled_date.desc()).all()])

@api_bp.get('/exams/dashboard/')
@api_token_required
def exam_dashboard():
    bid=request.args.get('branch_id',type=int); q=ExamAttempt.query
    if bid:q=q.filter(ExamAttempt.branch_id==bid)
    rows=q.all()
    return ok({'scheduled':sum(a.status=='Scheduled' for a in rows),'completed':sum(a.status=='Completed' for a in rows),'cancelled':sum(a.status=='Cancelled' for a in rows),'pass':sum(a.result=='Pass' for a in rows),'fail':sum(a.result=='Fail' for a in rows),'pending':sum(a.result=='Pending' for a in rows)})

# Expenses
@api_bp.get('/expenses/')
@api_token_required
def expenses():
    q=Expense.query; bid=request.args.get('branch_id',type=int); cid=request.args.get('category_id',type=int); status=request.args.get('status'); term=(request.args.get('q') or '').strip()
    if bid:q=q.filter(Expense.branch_id==bid)
    if cid:q=q.filter(Expense.category_id==cid)
    if status in ('Active','Cancelled'):q=q.filter(Expense.status==status)
    if term:q=q.filter(or_(Expense.category.ilike(f'%{term}%'),Expense.description.ilike(f'%{term}%'),Expense.payment_mode.ilike(f'%{term}%')))
    return ok([expense_dict(x) for x in q.order_by(Expense.date_incurred.desc()).all()])

@api_bp.post('/expenses/')
@api_token_required
def expense_create():
    d=body(); amount=d.get('amount');
    try: amount=float(amount)
    except (TypeError,ValueError): return fail('Valid amount is required.',422)
    if amount < 0:return fail('Amount cannot be negative.',422)
    category_id=d.get('category_id'); category=ExpenseCategory.query.get(int(category_id)) if category_id else None
    date_val=d.get('date_incurred')
    try: date_val=datetime.fromisoformat(str(date_val)).replace(tzinfo=None) if date_val else datetime.utcnow()
    except ValueError: return fail('date_incurred must be ISO date/datetime.',422)
    e=Expense(category=(category.name if category else (d.get('category') or 'Other')),category_id=category.id if category else None,amount=amount,description=d.get('description') or d.get('note'),date_incurred=date_val,branch_id=d.get('branch_id'),payment_mode=d.get('payment_mode'),status=d.get('status') or 'Active')
    db.session.add(e); db.session.commit(); return ok(expense_dict(e),'Expense created.',201)

@api_bp.get('/expenses/categories/')
@api_token_required
def expense_categories(): return ok([expense_category_dict(x) for x in ExpenseCategory.query.order_by(ExpenseCategory.name.asc()).all()])

@api_bp.post('/expenses/categories/')
@api_token_required
def expense_category_create():
    d=body(); name=(d.get('name') or '').strip()
    if not name:return fail('Category name is required.',422)
    if ExpenseCategory.query.filter(func.lower(ExpenseCategory.name)==name.lower()).first():return fail('Category already exists.',409)
    x=ExpenseCategory(name=name,status='Active');db.session.add(x);db.session.commit();return ok(expense_category_dict(x),'Category created.',201)

@api_bp.get('/expenses/budgets/')
@api_token_required
def expense_budgets(): return ok([budget_dict(x) for x in ExpenseBudget.query.order_by(ExpenseBudget.period_year.desc(),ExpenseBudget.period_month.desc()).all()])

@api_bp.get('/expenses/summary/')
@api_token_required
def expense_summary_api():
    bid=request.args.get('branch_id',type=int); q=Expense.query.filter(Expense.status=='Active')
    if bid:q=q.filter(Expense.branch_id==bid)
    rows=q.all(); total=sum(e.amount or 0 for e in rows)
    by_category={}
    for e in rows: by_category[e.category]=(by_category.get(e.category) or 0)+(e.amount or 0)
    return ok({'total':total,'count':len(rows),'by_category':by_category})
