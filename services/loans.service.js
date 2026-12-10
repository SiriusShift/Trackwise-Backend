import moment from "moment-timezone"; // must be moment-timezone — plain "moment" has no .tz()
import { prisma } from "../config/prisma.js";
import { getUserTimezone } from "../utils/userTimezone.js";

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
                    isActive: true
                }
            },
            // principal REPAYMENT rows paid toward this installment
            loanPayments: {
                select: {
                    id: true,
                    amount: true,
                    date: true,
                },
            }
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
                    date: true
                }
            }
        },
        orderBy: { installmentNo: "asc" },
    },
    payments: true,
    createdAt: true,
    updatedAt: true,
};

const sum = (arr = [], pick) => arr.reduce((acc, x) => acc + Number(pick(x) ?? 0), 0);
const round2 = (n) => Math.round(n * 100) / 100;
const sumByType = (payments, type) => sum(payments.filter((p) => p.type === type), (p) => p.amount);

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
    insts.reduce((acc, i) => {
        const b = bucket(i.dueDate, Math.max(Number(i.amountDue) - paidOf(i), 0), ctx);
        acc.overdue += b.overdue;
        acc.due += b.due;
        return acc;
    }, { overdue: 0, due: 0 });

const summarizePersonal = (loan, ctx) => {
    const principal = sumByType(loan.payments, "ADVANCE");       // all money handed over
    const repaid = sumByType(loan.payments, "REPAYMENT");
    const writtenOff = sumByType(loan.payments, "WRITE_OFF");
    const interest = sum(loan.installments, (i) => i.interest); // usually 0
    const totalPayable = principal + interest;
    const outstanding = Math.max(totalPayable - repaid - writtenOff, 0);

    const paidOf = (i) => sum(i.loanPayments, (p) => p.amount);
    const hasSchedule = loan.installments.length > 0;

    const scheduledUnpaid = sum(loan.installments, (i) =>
        Math.max(Number(i.amountDue) - paidOf(i), 0));

    // No schedule: the whole outstanding falls on the loan's single due date (if any).
    const { overdue, due } = hasSchedule
        ? bucketInstallments(loan.installments, paidOf, ctx)
        : bucket(loan.dueDate, outstanding, ctx);

    return {
        principal,
        interest,
        totalPayable,
        outstanding,
        remainingPrincipal: Math.max(principal - repaid - writtenOff, 0),
        unscheduled: hasSchedule ? Math.max(outstanding - scheduledUnpaid, 0) : 0,
        overdue,
        due,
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
    const outstanding = Math.max(trackedPayable - interestPaid - repaid - writtenOff, 0);

    const { overdue, due } = bucketInstallments(insts, (i) =>
        sum(i.payments, (p) => p.amount) + sum(i.loanPayments, (p) => p.amount), ctx);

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
    };
};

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
    const counts = { oweLength: 0, owedLength: 0, overdueLength: 0, owedOverdueLength: 0 };
    const amount = { owe: 0, owed: 0, due: 0, overdue: 0, owedDue: 0, owedOverdue: 0 };

    const loans = [...assetLoans, ...personalLoans].map((data) => {
        const type = data.direction ? "Personal" : "Bank";
        const direction = data.direction ?? "BORROWED";
        const summary = type === "Bank" ? summarizeBank(data, ctx) : summarizePersonal(data, ctx);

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

export const postLoan = async (userId, data) => {

}