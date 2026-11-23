import moment from "moment-timezone";

import { assertAccountsActive } from "./assets.service.js";
import { validateCategory } from "./categories.service.js";

import { AppError } from "../utils/AppError.js";

import { prisma } from "../config/prisma.js";

import {
  firstOccurrenceOnOrAfter,
  nextOccurrenceAfter,
} from "../utils/recurringSchedule.js";

const getUserTimezone = async (userId, tx = prisma) => {
  const settings = userId
    ? await tx.settings.findFirst({
      where: { userId: Number(userId) },
      select: { timezone: true },
    })
    : null;
  return settings?.timezone || "UTC";
};

const sortDays = (days) => [...days].map(Number).sort((a, b) => a - b);

// NOTE: the cron stops on a date it already handled and never advances, so a
// recalculated due date has to skip those. FAILED cycles can still be retried.
const firstUnhandledOccurrence = async (recurringId, item, date, timezone) => {
  let candidate = firstOccurrenceOnOrAfter(item, date, timezone);
  while (
    await prisma.recurringLog.findFirst({
      where: {
        recurringId,
        firedAt: candidate.toDate(),
        result: { not: "FAILED" },
      },
      select: { id: true },
    })
  ) {
    candidate = nextOccurrenceAfter(item, candidate, timezone);
  }
  return candidate;
};

/*
|--------------------------------------------------------------------------
| Create Recurring Transaction
|--------------------------------------------------------------------------
*/
export const postRecurring = async (userId, data) => {
  const amount = Number(data.amount);
  const categoryId = Number(data.category);
  const assetFromId = Number(data?.account);
  // The form sends a plain id; Joi also accepts { id }.
  const assetToId = Number(data?.to?.id ?? data?.to);
  const type = data?.type;

  if (!["Expense", "Income", "Transfer"].includes(type)) {
    throw new AppError("Invalid transaction type", 400);
  }

  await validateCategory(categoryId);
  await assertAccountsActive(userId, [
    assetFromId,
    type === "Transfer" ? assetToId : null,
  ]);

  const recurringData = {
    user: { connect: { id: userId } },
    type,
    category: { connect: { id: categoryId } },
    amount,
    description: data?.description,
    startDate: data?.date,
    // NOTE: first due date IS the start date. It used to be start + interval, which skipped
    // the first occurrence (no reminder / no auto-log on the start date). The hourly cron
    // (config/cron.js) creates the transaction or reminder once that day arrives, so a
    // start date of today is picked up within the hour and no immediate insert is needed here.
    nextDueDate: new Date(data?.date),
    interval: Number(data?.every),
    unit: data?.frequency,
    behaviour: data?.behaviour,
  };

  if (data?.daysOfMonth?.length) {
    const daysOfMonth = sortDays(data.daysOfMonth);
    const timezone = await getUserTimezone(userId);
    recurringData.daysOfMonth = daysOfMonth;
    recurringData.interval = 1;
    recurringData.unit = "month";
    recurringData.nextDueDate = firstOccurrenceOnOrAfter(
      { daysOfMonth },
      data.date,
      timezone,
    ).toDate();
  }

  if (type === "Expense" || type === "Transfer" || type === "Income") {
    recurringData.fromAsset = { connect: { id: assetFromId } };
  }

  if (type === "Transfer") {
    recurringData.toAsset = { connect: { id: assetToId } };
  }

  if (data?.endDate) {
    recurringData.endDate = data.endDate;
  }

  return prisma.recurringTransaction.create({ data: recurringData });
};

/*
|--------------------------------------------------------------------------
| Get Recurring Transactions
|--------------------------------------------------------------------------
*/
// Which rows each `status` filter returns. ENDED covers cancelled schedules
// (isActive: false) as well as ones the cron closed after their endDate.
const STATUS_FILTERS = {
  ACTIVE: { isActive: true, status: "ACTIVE" },
  PAUSED: { isActive: true, status: "PAUSED" },
  ENDED: { isActive: false },
  ALL: {},
};

export const getRecurring = async (userId, query) => {
  const { search, pageIndex, pageSize, Categories, startDate, endDate, type } =
    query;
  // NOTE: defaults to ACTIVE so existing callers (widgets) keep their behaviour.
  const status = String(query.status ?? "ACTIVE").toUpperCase();

  if (!(status in STATUS_FILTERS)) {
    throw new AppError("Invalid recurring status", 400);
  }

  const filters = {
    userId: Number(userId),
    ...STATUS_FILTERS[status],
    ...(type ? { type } : {}),
    ...(startDate && endDate
      ? {
        nextDueDate: {
          gte: new Date(startDate),
          lte: new Date(endDate),
        },
      }
      : {}),
  };

  if (search) {
    filters.description = {
      contains: search,
      mode: "insensitive",
    };
  }

  if (Categories !== undefined) {
    filters.categoryId = {
      in: JSON.parse(Categories),
    };
  }

  // NOTE: pagination is opt-in. Lists of schedules are short, and a silent
  // 10-row cap made the widgets under-count.
  const paginate = Number(pageSize) > 0;
  const size = paginate ? Number(pageSize) : undefined;
  const page = Number(pageIndex) >= 0 ? Number(pageIndex) : 0;

  const [totalCount, recurring] = await Promise.all([
    prisma.recurringTransaction.count({ where: filters }),
    prisma.recurringTransaction.findMany({
      where: filters,
      orderBy: [{ nextDueDate: "asc" }, { id: "asc" }],
      ...(paginate && { skip: page * size, take: size }),
      // NOTE: no `user` (it leaked the user record) and no generated* lists
      // (every past transaction per row); the history endpoint covers those.
      select: {
        id: true,
        type: true,
        category: true,
        fromAsset: true,
        toAsset: true,
        description: true,
        amount: true,
        startDate: true,
        nextDueDate: true,
        interval: true,
        unit: true,
        daysOfMonth: true,
        status: true,
        isActive: true,
        endDate: true,
        endedAt: true,
        lastTriggeredAt: true,
        behaviour: true,
      },
    }),
  ]);

  return {
    data: recurring,
    totalCount,
    totalPages: paginate ? Math.ceil(totalCount / size) : 1,
  };
};

/*
|--------------------------------------------------------------------------
| Edit Recurring
|--------------------------------------------------------------------------
*/
export const editRecurring = async (userId, id, data) => {
  const existing = await prisma.recurringTransaction.findFirst({
    where: { id: Number(id), userId: Number(userId) },
  });

  if (!existing) throw new AppError("Recurring transaction not found", 404);

  const amount = Number(data.amount);
  const categoryId = Number(data.category);
  const assetFromId = Number(data?.account);
  // The form sends a plain id; Joi also accepts { id }.
  const assetToId = Number(data?.to?.id ?? data?.to);
  const type = data?.type;

  if (!["Expense", "Income", "Transfer"].includes(type)) {
    throw new AppError("Invalid transaction type", 400);
  }

  await validateCategory(categoryId);
  await assertAccountsActive(userId, [
    assetFromId,
    type === "Transfer" ? assetToId : null,
  ]);

  const updateData = {
    type,
    category: { connect: { id: categoryId } },
    amount,
    description: data?.description,
    interval: Number(data?.every),
    unit: data?.frequency,
    behaviour: data?.behaviour,
    endDate: data?.endDate ? data.endDate : null,
  };

  // NOTE: only reset the schedule when the start date actually changed; otherwise keep
  // nextDueDate so editing e.g. the amount doesn't re-trigger an already processed cycle.
  const newStart = new Date(data?.date);
  if (data?.date && newStart.getTime() !== existing.startDate.getTime()) {
    updateData.startDate = newStart;
    updateData.nextDueDate = newStart;
  }

  // NOTE: a schedule can't switch between interval and days, so the interval
  // fields stay fixed here and incoming days are ignored on an interval schedule.
  if (existing.daysOfMonth.length) {
    delete updateData.interval;
    delete updateData.unit;

    const daysOfMonth = data?.daysOfMonth?.length
      ? sortDays(data.daysOfMonth)
      : existing.daysOfMonth;
    const daysChanged =
      daysOfMonth.join() !== sortDays(existing.daysOfMonth).join();

    if (daysChanged) updateData.daysOfMonth = daysOfMonth;

    if (daysChanged || updateData.startDate) {
      const timezone = await getUserTimezone(userId);
      const start = updateData.startDate ?? existing.startDate;
      const today = moment().tz(timezone).startOf("day");
      updateData.nextDueDate = (
        await firstUnhandledOccurrence(
          existing.id,
          { daysOfMonth },
          moment.max(moment(start), today),
          timezone,
        )
      ).toDate();
    }
  }

  updateData.fromAsset =
    type === "Expense" || type === "Transfer"  || 
    type === "Income" 
      ? { connect: { id: assetFromId } }
      : { disconnect: true };

  updateData.toAsset = type === "Transfer"
      ? { connect: { id: assetToId } }
      : { disconnect: true };

  return prisma.recurringTransaction.update({
    where: { id: existing.id },
    data: updateData,
  });
};

/*
|--------------------------------------------------------------------------
| Cancel Recurring
|--------------------------------------------------------------------------
*/
export const cancelRecurring = async (userId, id) => {
  const existing = await prisma.recurringTransaction.findFirst({
    where: { id: Number(id), userId: Number(userId) },
    select: { id: true },
  });

  if (!existing) throw new AppError("Recurring transaction not found", 404);

  await prisma.recurringTransaction.update({
    where: {
      id: existing.id,
    },
    data: {
      isActive: false,
      status: "ENDED",
      endedAt: new Date(),
    },
  });

  return { success: true };

};

/*
|--------------------------------------------------------------------------
| Pause / Resume Recurring
|--------------------------------------------------------------------------
*/
const findOpenRecurring = async (userId, id) => {
  const existing = await prisma.recurringTransaction.findFirst({
    where: { id: Number(id), userId: Number(userId), isActive: true },
  });
  if (!existing) throw new AppError("Recurring transaction not found", 404);
  return existing;
};

// The cron and the schedule list only pick up ACTIVE rows, so a paused
// schedule creates nothing and sends no reminders.
export const pauseRecurring = async (userId, id) => {
  const existing = await findOpenRecurring(userId, id);
  if (existing.status === "PAUSED") return existing;

  return prisma.recurringTransaction.update({
    where: { id: existing.id },
    data: { status: "PAUSED" },
  });
};

// NOTE: cycles that fell due while paused are skipped, not caught up:
// otherwise AUTO_LOG would create every missed transaction on resume.
export const resumeRecurring = async (userId, id) => {
  const existing = await findOpenRecurring(userId, id);
  if (existing.status !== "PAUSED") return existing;

  const timezone = await getUserTimezone(userId);
  const today = moment().tz(timezone).startOf("day");
  const currentDue = moment(existing.nextDueDate).tz(timezone).startOf("day");

  const nextDue = currentDue.isBefore(today)
    ? await firstUnhandledOccurrence(existing.id, existing, today, timezone)
    : currentDue;

  const ended =
    existing.endDate &&
    nextDue.isAfter(moment(existing.endDate).tz(timezone).endOf("day"));

  return prisma.recurringTransaction.update({
    where: { id: existing.id },
    data: {
      nextDueDate: nextDue.toDate(),
      ...(ended
        ? { status: "ENDED", isActive: false, endedAt: new Date() }
        : { status: "ACTIVE" }),
    },
  });
};

// `tx` lets callers advance the schedule inside their own $transaction.
export const transactBill = async (id, userId, tx = prisma) => {
  const recurring = await tx.recurringTransaction.findUnique({
    where: { id: Number(id) },
  });

  if (!recurring) throw new AppError("Recurring bill not found", 404);

  const timezone = await getUserTimezone(userId, tx);

  // NOTE: same rule as the cron.
  const currentDue = moment(recurring.nextDueDate).tz(timezone).startOf("day");
  const next = nextOccurrenceAfter(recurring, currentDue, timezone);

  const ended =
    recurring.endDate && next.isAfter(moment(recurring.endDate).tz(timezone).endOf("day"));

  await tx.recurringTransaction.update({
    where: { id: recurring.id },
    data: {
      nextDueDate: next.toDate(),
      lastTriggeredAt: new Date(),
      // NOTE: close the schedule when the next cycle would fall after endDate.
      ...(ended && { status: "ENDED", isActive: false }),
    },
  });

  return { success: true };
};
