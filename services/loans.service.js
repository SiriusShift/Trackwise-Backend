import moment from "moment-timezone"; // must be moment-timezone — plain "moment" has no .tz()
import { prisma } from "../config/prisma.js";
import { AppError } from "../utils/AppError.js";
import { getUserTimezone } from "../utils/userTimezone.js";
import { resolveFeeCategory } from "./schedules/creditStatements.service.js";

// Bank-style loans: a LoanDetail with amortization details and installments.
const loanDetailSelect = {
  id: true,
  name: true,
  institution: true,
  currency: true,
  status: true,
  archivedAt: true,
  includeInNetWorth: true,
  icon: true,
  originalPrincipal: true,
  interestRate: true,
  interestPeriod: true,
  interestMethod: true,
  termMonths: true,
  loanDetailPayments: true,
  // minimumPayment: true,
  startDate: true,
  installments: {
    select: {
      id: true,
      installmentNo: true,
      dueDate: true,
      principal: true,
      interest: true,
      amountDue: true,
      // interest (and fee) Expenses paid toward this installment
      payments: {
        select: {
          id: true,
          amount: true,
          description: true,
          date: true,
        },
        where: {
          isActive: true,
        },
      },
      // principal REPAYMENT rows paid toward this installment
      loanPayments: {
        select: {
          id: true,
          amount: true,
          date: true,
        },
      },
    },
    orderBy: { installmentNo: "asc" },
  },
  createdAt: true,
  updatedAt: true,
};

// Personal loans: money borrowed from / lent to a person.
const loanSelect = {
  id: true,
  direction: true,
  counterparty: true,
  title: true,
  currency: true,
  dueDate: true,
  status: true,
  closedAt: true,
  includeInNetWorth: true,
  notes: true,
  installments: {
    select: {
      id: true,
      installmentNo: true,
      dueDate: true,
      principal: true,
      interest: true,
      amountDue: true,
      loanPayments: {
        select: {
          id: true,
          amount: true,
          date: true,
        },
      },
    },
    orderBy: { installmentNo: "asc" },
  },
  payments: true,
  createdAt: true,
  updatedAt: true,
};

const sum = (arr = [], pick) =>
  arr.reduce((acc, x) => acc + Number(pick(x) ?? 0), 0);
const round2 = (n) => Math.round(n * 100) / 100;
const sumByType = (payments, type) =>
  sum(
    payments.filter((p) => p.type === type),
    (p) => p.amount,
  );

// Splits an unpaid amount into overdue (due before today) or due (today .. end of this month).
// ctx = { timezone, today, monthEnd }, built once in getLoans.
const bucket = (dueDate, left, ctx) => {
  if (!dueDate || left <= 0) return { overdue: 0, due: 0 };
  const d = moment(dueDate).tz(ctx.timezone);
  if (d.isBefore(ctx.today)) return { overdue: left, due: 0 };
  if (d.isSameOrBefore(ctx.monthEnd)) return { overdue: 0, due: left };
  return { overdue: 0, due: 0 };
};

// paidOf(installment) -> amount already paid toward that installment
const bucketInstallments = (insts, paidOf, ctx) =>
  insts.reduce(
    (acc, i) => {
      const b = bucket(
        i.dueDate,
        Math.max(Number(i.amountDue) - paidOf(i), 0),
        ctx,
      );
      acc.overdue += b.overdue;
      acc.due += b.due;
      return acc;
    },
    { overdue: 0, due: 0 },
  );

const summarizePersonal = (loan, ctx) => {
  const insts = loan.installments; // already ordered by installmentNo in loanDetailSelect

  const principal = sumByType(loan.payments, "ADVANCE"); // all money handed over
  const repaid = sumByType(loan.payments, "REPAYMENT");
  const writtenOff = sumByType(loan.payments, "WRITE_OFF");
  const interest = sum(loan.installments, (i) => i.interest); // usually 0
  const totalPayable = principal + interest;
  const outstanding = Math.max(totalPayable - repaid - writtenOff, 0);

  const paidOf = (i) => sum(i.loanPayments, (p) => p.amount);
  const hasSchedule = loan.installments.length > 0;

  const scheduledUnpaid = sum(loan.installments, (i) =>
    Math.max(Number(i.amountDue) - paidOf(i), 0),
  );

  // No schedule: the whole outstanding falls on the loan's single due date (if any).
  const { overdue, due } = hasSchedule
    ? bucketInstallments(loan.installments, paidOf, ctx)
    : bucket(loan.dueDate, outstanding, ctx);

  const nextUnpaid = insts.find((i) => Number(i.amountDue) - paidOf(i) > 0.005);
  const dueDate = nextUnpaid?.dueDate ?? null; // null = fully paid

  return {
    principal,
    interest,
    totalPayable,
    outstanding,
    remainingPrincipal: Math.max(principal - repaid - writtenOff, 0),
    unscheduled: hasSchedule ? Math.max(outstanding - scheduledUnpaid, 0) : 0,
    overdue,
    due,
    dueDate: loan.dueDate ?? dueDate
  };
};

const summarizeBank = (loan, ctx) => {
  const insts = loan.installments; // already ordered by installmentNo in loanDetailSelect
  const advanced = sumByType(loan.loanDetailPayments, "ADVANCE");
  const repaid = sumByType(loan.loanDetailPayments, "REPAYMENT");
  const writtenOff = sumByType(loan.loanDetailPayments, "WRITE_OFF");

  // Installment payments are split: interest as Expenses (`payments`),
  // principal as LoanPayment REPAYMENT rows (`loanPayments`).
  const interestPaid = sum(insts, (i) => sum(i.payments, (p) => p.amount));

  const paidBeforeTracking = (insts[0]?.installmentNo ?? 1) - 1;
  const perInstallment = Number(insts[0]?.amountDue ?? 0);

  const principal = Number(loan.originalPrincipal);
  const trackedPayable = sum(insts, (i) => i.amountDue);
  const untrackedPayable = paidBeforeTracking * perInstallment; // exact for ADD_ON only
  const totalPayable = trackedPayable + untrackedPayable;

  // Remaining principal + interest on the tracked schedule. Uses all REPAYMENT rows,
  // so prepayments not linked to an installment still reduce it.
  const outstanding = Math.max(
    trackedPayable - interestPaid - repaid - writtenOff,
    0,
  );

  const paidOf = (i) =>
    sum(i.payments, (p) => p.amount) + sum(i.loanPayments, (p) => p.amount);

  const { overdue, due } = bucketInstallments(
    insts,
    (i) =>
      sum(i.payments, (p) => p.amount) + sum(i.loanPayments, (p) => p.amount),
    ctx,
  );

  const nextUnpaid = insts.find((i) => Number(i.amountDue) - paidOf(i) > 0.005);
  const dueDate = nextUnpaid?.dueDate ?? null; // null = fully paid
  return {
    principal,
    interest: totalPayable - principal,
    totalPayable,
    trackedPayable,
    outstanding,
    // ADVANCE is the opening balance for loans tracked mid-term, so this works for those too
    remainingPrincipal: Math.max(advanced - repaid - writtenOff, 0), // for net worth
    overdue,
    due,
    dueDate
  };
};

const createInstallment = () => { };

export const getLoans = async (userId, { status = "ACTIVE" } = {}) => {
  const timezone = await getUserTimezone(userId);
  const now = moment().tz(timezone);
  const ctx = {
    timezone,
    today: now.clone().startOf("day"),
    monthEnd: now.clone().endOf("month"),
  };

  const [assetLoans, personalLoans] = await Promise.all([
    prisma.loanDetail.findMany({
      where: {
        userId: Number(userId),
        ...(status && { status }),
      },
      select: loanDetailSelect,
      orderBy: [{ startDate: "asc" }, { createdAt: "asc" }],
    }),
    prisma.loan.findMany({
      where: {
        userId: Number(userId),
        ...(status && { status }),
      },
      select: loanSelect,
      orderBy: [
        { dueDate: { sort: "asc", nulls: "last" } },
        { createdAt: "asc" },
      ],
    }),
  ]);

  // owe* / due / overdue: what you have to pay (BORROWED, incl. all bank loans).
  // owed*: what people have to pay you (LENT).
  const counts = {
    oweLength: 0,
    owedLength: 0,
    overdueLength: 0,
    owedOverdueLength: 0,
  };
  const amount = {
    owe: 0,
    owed: 0,
    due: 0,
    overdue: 0,
    owedDue: 0,
    owedOverdue: 0,
  };

  const loans = [...assetLoans, ...personalLoans].map((data) => {
    const type = data.direction ? "Personal" : "Bank";
    const direction = data.direction ?? "BORROWED";
    const summary =
      type === "Bank" ? summarizeBank(data, ctx) : summarizePersonal(data, ctx);

    if (direction === "LENT") {
      counts.owedLength += 1;
      amount.owed += summary.outstanding;
      amount.owedDue += summary.due;
      amount.owedOverdue += summary.overdue;
      if (summary.overdue > 0) counts.owedOverdueLength += 1;
    } else {
      counts.oweLength += 1;
      amount.owe += summary.outstanding;
      amount.due += summary.due;
      amount.overdue += summary.overdue;
      if (summary.overdue > 0) counts.overdueLength += 1;
    }

    return {
      key: `${type}-${data.id}`, // ids come from two tables and can collide
      id: data.id,
      type,
      direction,
      name: data.name ?? data.title,
      counterparty: data.counterparty,
      currency: data.currency,
      outstanding: round2(summary.outstanding),
      principal: round2(summary.principal),
      remainingPrincipal: round2(summary.remainingPrincipal),
      totalPayable: round2(summary.totalPayable),
      totalInterest: round2(summary.interest),
      dueDate: summary.dueDate
      // due: round2(summary.due),
      // overdue: round2(summary.overdue),
    };
  });

  for (const k of Object.keys(amount)) amount[k] = round2(amount[k]);

  return {
    loans,
    summary: {
      ...counts,
      ...amount,
    },
  };
};

// How each interest method states its rate (see LoanDetail.interestRate).
const INTEREST_PERIOD = { ADD_ON: "MONTHLY", REDUCING_BALANCE: "ANNUAL" };

// Splits `total` into `n` 2-decimal parts that add up exactly; the last part
// takes the rounding remainder.
const splitEvenly = (total, n) => {
  const each = round2(total / n);
  return Array.from({ length: n }, (_, i) =>
    i === n - 1 ? round2(total - each * (n - 1)) : each,
  );
};

// Principal and interest for each month of a bank loan.
const buildSchedule = ({ amount, months, method, rate, fee }) => {
  const principals = splitEvenly(amount, months);

  if (method === "ADD_ON") {
    // Monthly rate on the original principal, every month (not on the balance).
    const interest = round2(amount * (rate / 100));
    return principals.map((principal) => ({ principal, interest }));
  }

  if (method === "REDUCING_BALANCE") {
    // Standard amortization: equal payments, interest on the remaining balance.
    const r = rate / 100 / 12;
    if (r === 0) return principals.map((principal) => ({ principal, interest: 0 }));
    const payment = (amount * r) / (1 - (1 + r) ** -months);
    let balance = amount;
    return Array.from({ length: months }, (_, i) => {
      const interest = round2(balance * r);
      const principal =
        i === months - 1 ? round2(balance) : round2(payment - interest);
      balance = round2(balance - principal);
      return { principal, interest };
    });
  }

  if (method === "FLAT_FEE") {
    const fees = splitEvenly(fee, months);
    return principals.map((principal, i) => ({ principal, interest: fees[i] }));
  }

  return principals.map((principal) => ({ principal, interest: 0 }));
};

const createBankLoan = async (userId, data) => {
  const amount = Number(data.amount);
  const months = Number(data.duration);
  const method = data.behaviour ?? "NONE";
  const rate = Number(data.interest) || 0;
  const fee = Number(data.fee) || 0;
  const accountId = Number(data.account?.id);
  const firstPayment = moment(data.firstPayment);

  if (!(amount > 0)) throw new AppError("Amount must be greater than 0", 400);
  if (!Number.isInteger(months) || months < 1)
    throw new AppError("Duration must be a whole number of months", 400);
  if (!accountId) throw new AppError("Account is required", 400);
  if ((method === "ADD_ON" || method === "REDUCING_BALANCE") && !firstPayment.isValid())
    throw new AppError("First payment date is required", 400);

  // Whatever the bank kept out of the release is a processing fee. A blank
  // "amount received" means the full amount was released.
  const received = Number(data.amountReceived) || amount;
  if (received > amount)
    throw new AppError("Amount received can't be more than the amount", 400);
  const processingFee = round2(amount - received);

  const schedule = buildSchedule({ amount, months, method, rate, fee });
  const now = new Date();

  return prisma.$transaction(async (tx) => {
    const loan = await tx.loanDetail.create({
      data: {
        userId,
        name: data.title,
        institution: data.counterparty,
        currency: data.account.currency,
        originalPrincipal: amount,
        interestMethod: method,
        termMonths: months,
        startDate: now,
        ...(INTEREST_PERIOD[method] && {
          interestRate: rate,
          interestPeriod: INTEREST_PERIOD[method],
        }),
        loanDetailPayments: {
          create: {
            type: "ADVANCE",
            amount,
            assetId: accountId,
            date: now,
          },
        },
        installments: {
          create: schedule.map(({ principal, interest }, i) => ({
            installmentNo: i + 1,
            dueDate: firstPayment.clone().add(i, "month").toDate(),
            principal,
            interest,
            amountDue: round2(principal + interest),
          })),
        },
      },
    });

    if (processingFee > 0) {
      await tx.expense.create({
        data: {
          userId,
          date: now,
          description: `Processing fee for ${data.title}`,
          amount: processingFee,
          status: "Completed",
          assetId: accountId,
          categoryId: await resolveFeeCategory(tx, userId),
        },
      });
    }

    return tx.loanDetail.findUnique({
      where: { id: loan.id },
      select: loanDetailSelect,
    });
  });
};

const createPersonalLoan = async (userId, data) => {
  const amount = Number(data.amount);
  const accountId = Number(data.account?.id);
  const method = data.method;

  if (!(amount > 0)) throw new AppError("Amount must be greater than 0", 400);
  if (!accountId) throw new AppError("Account is required", 400);
  if (method === "ONCE" && !moment(data.dueDate).isValid())
    throw new AppError("Due date is required", 400);

  let installments = [];
  if (method === "SPLIT") {
    const months = Number(data.paymentTerm);
    const firstPayment = moment(data.firstPayment);
    const every = Number(data.every) || 1;
    const unit = data.frequency || "month";

    if (!Number.isInteger(months) || months < 2)
      throw new AppError("Number of payments must be at least 2", 400);
    if (!firstPayment.isValid())
      throw new AppError("First payment date is required", 400);

    installments = splitEvenly(amount, months).map((principal, i) => ({
      installmentNo: i + 1,
      dueDate: firstPayment.clone().add(i * every, unit).toDate(),
      principal,
      interest: 0,
      amountDue: principal,
    }));
  }

  return prisma.$transaction(async (tx) => {
    const loan = await tx.loan.create({
      data: {
        userId,
        direction: data.direction,
        title: data.purpose,
        counterparty: data.counterparty,
        currency: data.account.currency,
        dueDate: method === "ONCE" ? data.dueDate : null,
        payments: {
          create: { type: "ADVANCE", amount, assetId: accountId, date: data.date },
        },
        ...(installments.length && { installments: { create: installments } }),
      },
    });

    return tx.loan.findUnique({ where: { id: loan.id }, select: loanSelect });
  });
};

export const postLoan = async (userId, data) => {
  if (data.type === "BANK") return createBankLoan(userId, data);
  else return createPersonalLoan(userId, data)
};
