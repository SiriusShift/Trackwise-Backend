/*
  Warnings:

  - You are about to alter the column `amount` on the `Expense` table. The data in that column could be lost. The data in that column will be cast from `Decimal(65,30)` to `Decimal(20,2)`.
  - You are about to alter the column `amount` on the `Income` table. The data in that column could be lost. The data in that column will be cast from `Decimal(65,30)` to `Decimal(20,2)`.
  - You are about to drop the column `nextDueDate` on the `LoanDetail` table. All the data in the column will be lost.
  - You are about to drop the column `amountPaid` on the `LoanInstallment` table. All the data in the column will be lost.
  - You are about to drop the column `expenseId` on the `LoanInstallment` table. All the data in the column will be lost.
  - You are about to drop the column `paidAt` on the `LoanInstallment` table. All the data in the column will be lost.
  - You are about to drop the column `status` on the `LoanInstallment` table. All the data in the column will be lost.
  - You are about to alter the column `amount` on the `RecurringTransaction` table. The data in that column could be lost. The data in that column will be cast from `Decimal(65,30)` to `Decimal(20,2)`.
  - You are about to alter the column `amount` on the `Transfer` table. The data in that column could be lost. The data in that column will be cast from `Decimal(65,30)` to `Decimal(20,2)`.

*/
-- CreateEnum
CREATE TYPE "LoanDirection" AS ENUM ('BORROWED', 'LENT');

-- CreateEnum
CREATE TYPE "LoanStatus" AS ENUM ('ACTIVE', 'PAID', 'WRITTEN_OFF');

-- CreateEnum
CREATE TYPE "LoanPaymentType" AS ENUM ('ADVANCE', 'REPAYMENT');

-- DropForeignKey
ALTER TABLE "LoanInstallment" DROP CONSTRAINT "LoanInstallment_expenseId_fkey";

-- DropIndex
DROP INDEX "LoanInstallment_dueDate_idx";

-- DropIndex
DROP INDEX "LoanInstallment_expenseId_key";

-- DropIndex
DROP INDEX "LoanInstallment_loanId_idx";

-- AlterTable
ALTER TABLE "Expense" ADD COLUMN     "loanInstallmentId" INTEGER,
ALTER COLUMN "amount" SET DATA TYPE DECIMAL(20,2);

-- AlterTable
ALTER TABLE "Income" ALTER COLUMN "amount" SET DATA TYPE DECIMAL(20,2);

-- AlterTable
ALTER TABLE "LoanDetail" DROP COLUMN "nextDueDate",
ALTER COLUMN "interestRate" DROP NOT NULL,
ALTER COLUMN "termMonths" DROP NOT NULL,
ALTER COLUMN "minimumPayment" DROP NOT NULL,
ALTER COLUMN "interestMethod" DROP NOT NULL,
ALTER COLUMN "interestPeriod" DROP NOT NULL;

-- UpdateTable
UPDATE "Expense" e SET "loanInstallmentId" = li.id
FROM "LoanInstallment" li WHERE li."expenseId" = e.id;
-- AlterTable
ALTER TABLE "LoanInstallment" DROP COLUMN "amountPaid",
DROP COLUMN "expenseId",
DROP COLUMN "paidAt",
DROP COLUMN "status",
ADD COLUMN     "note" TEXT,
ADD COLUMN     "skippedAt" TIMESTAMP(3),
ADD COLUMN     "waivedAt" TIMESTAMP(3);

-- AlterTable
ALTER TABLE "RecurringTransaction" ALTER COLUMN "amount" SET DATA TYPE DECIMAL(20,2);

-- AlterTable
ALTER TABLE "Transfer" ALTER COLUMN "amount" SET DATA TYPE DECIMAL(20,2);

-- DropEnum
DROP TYPE "LoanInstallmentStatus";

-- CreateTable
CREATE TABLE "Loan" (
    "id" SERIAL NOT NULL,
    "userId" INTEGER NOT NULL,
    "direction" "LoanDirection" NOT NULL,
    "counterparty" TEXT NOT NULL,
    "title" TEXT,
    "currency" TEXT NOT NULL,
    "dueDate" TIMESTAMP(3),
    "status" "LoanStatus" NOT NULL DEFAULT 'ACTIVE',
    "closedAt" TIMESTAMP(3),
    "archivedAt" TIMESTAMP(3),
    "includeInNetWorth" BOOLEAN NOT NULL DEFAULT true,
    "notes" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "Loan_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "LoanPayment" (
    "id" SERIAL NOT NULL,
    "loanId" INTEGER NOT NULL,
    "assetId" INTEGER NOT NULL,
    "direction" "LoanDirection" NOT NULL,
    "type" "LoanPaymentType" NOT NULL,
    "amount" DECIMAL(20,2) NOT NULL,
    "date" TIMESTAMP(3) NOT NULL,
    "note" TEXT,

    CONSTRAINT "LoanPayment_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE INDEX "Loan_userId_status_idx" ON "Loan"("userId", "status");

-- CreateIndex
CREATE INDEX "LoanPayment_assetId_direction_type_idx" ON "LoanPayment"("assetId", "direction", "type");

-- CreateIndex
CREATE INDEX "LoanPayment_loanId_date_idx" ON "LoanPayment"("loanId", "date");

-- CreateIndex
CREATE INDEX "Expense_assetId_idx" ON "Expense"("assetId");

-- CreateIndex
CREATE INDEX "Expense_userId_date_idx" ON "Expense"("userId", "date");

-- CreateIndex
CREATE INDEX "Expense_loanInstallmentId_idx" ON "Expense"("loanInstallmentId");

-- CreateIndex
CREATE INDEX "Income_userId_date_idx" ON "Income"("userId", "date");

-- CreateIndex
CREATE INDEX "Income_assetId_idx" ON "Income"("assetId");

-- CreateIndex
CREATE INDEX "LoanInstallment_loanId_dueDate_idx" ON "LoanInstallment"("loanId", "dueDate");

-- CreateIndex
CREATE INDEX "Transfer_fromAssetId_idx" ON "Transfer"("fromAssetId");

-- CreateIndex
CREATE INDEX "Transfer_toAssetId_idx" ON "Transfer"("toAssetId");

-- CreateIndex
CREATE INDEX "Transfer_creditStatementId_idx" ON "Transfer"("creditStatementId");

-- CreateIndex
CREATE INDEX "Transfer_userId_date_idx" ON "Transfer"("userId", "date");

-- AddForeignKey
ALTER TABLE "Loan" ADD CONSTRAINT "Loan_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "LoanPayment" ADD CONSTRAINT "LoanPayment_loanId_fkey" FOREIGN KEY ("loanId") REFERENCES "Loan"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "LoanPayment" ADD CONSTRAINT "LoanPayment_assetId_fkey" FOREIGN KEY ("assetId") REFERENCES "Asset"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "Expense" ADD CONSTRAINT "Expense_loanInstallmentId_fkey" FOREIGN KEY ("loanInstallmentId") REFERENCES "LoanInstallment"("id") ON DELETE SET NULL ON UPDATE CASCADE;
