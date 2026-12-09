/*
  Warnings:

  - The values [LOAN] on the enum `AssetCategory` will be removed. If these variants are still used in the database, this will fail.
  - The values [PERSONAL,HOME,AUTO] on the enum `AssetSubtype` will be removed. If these variants are still used in the database, this will fail.
  - You are about to alter the column `amount` on the `Expense` table. The data in that column could be lost. The data in that column will be cast from `Decimal(65,30)` to `Decimal(20,2)`.
  - You are about to alter the column `amount` on the `Income` table. The data in that column could be lost. The data in that column will be cast from `Decimal(65,30)` to `Decimal(20,2)`.
  - You are about to drop the column `assetId` on the `LoanDetail` table. All the data in the column will be lost.
  - You are about to drop the column `minimumPayment` on the `LoanDetail` table. All the data in the column will be lost.
  - You are about to drop the column `nextDueDate` on the `LoanDetail` table. All the data in the column will be lost.
  - You are about to drop the column `amountPaid` on the `LoanInstallment` table. All the data in the column will be lost.
  - You are about to drop the column `expenseId` on the `LoanInstallment` table. All the data in the column will be lost.
  - You are about to drop the column `paidAt` on the `LoanInstallment` table. All the data in the column will be lost.
  - You are about to drop the column `status` on the `LoanInstallment` table. All the data in the column will be lost.
  - You are about to alter the column `amount` on the `RecurringTransaction` table. The data in that column could be lost. The data in that column will be cast from `Decimal(65,30)` to `Decimal(20,2)`.
  - You are about to alter the column `amount` on the `Transfer` table. The data in that column could be lost. The data in that column will be cast from `Decimal(65,30)` to `Decimal(20,2)`.
  - A unique constraint covering the columns `[personalLoanId,installmentNo]` on the table `LoanInstallment` will be added. If there are existing duplicate values, this will fail.
  - Added the required column `name` to the `LoanDetail` table without a default value. This is not possible if the table is not empty.
  - Added the required column `userId` to the `LoanDetail` table without a default value. This is not possible if the table is not empty.

*/
-- CreateEnum
CREATE TYPE "LoanDirection" AS ENUM ('BORROWED', 'LENT');

-- CreateEnum
CREATE TYPE "LoanStatus" AS ENUM ('ACTIVE', 'PAID', 'WRITTEN_OFF');

-- CreateEnum
CREATE TYPE "LoanPaymentType" AS ENUM ('ADVANCE', 'REPAYMENT', 'WRITE_OFF');

-- Data migration: bank loans move off Asset(LOAN) onto a standalone LoanDetail.
-- Copy the identity fields from the linked asset before that asset is removed.
ALTER TABLE "LoanDetail" ADD COLUMN     "name" TEXT,
ADD COLUMN     "userId" INTEGER,
ADD COLUMN     "institution" TEXT,
ADD COLUMN     "currency" TEXT NOT NULL DEFAULT 'PHP',
ADD COLUMN     "includeInNetWorth" BOOLEAN NOT NULL DEFAULT true,
ADD COLUMN     "archivedAt" TIMESTAMP(3);

UPDATE "LoanDetail" ld
SET "name" = a."name",
    "userId" = a."userId",
    "institution" = a."institution",
    "currency" = a."currency",
    "includeInNetWorth" = a."includeInNetWorth",
    "archivedAt" = CASE WHEN a."isActive" THEN NULL ELSE COALESCE(a."closedAt", a."updatedAt") END
FROM "Asset" a
WHERE a."id" = ld."assetId";

ALTER TABLE "LoanDetail" ALTER COLUMN "name" SET NOT NULL,
ALTER COLUMN "userId" SET NOT NULL;

-- DropForeignKey
ALTER TABLE "LoanDetail" DROP CONSTRAINT "LoanDetail_assetId_fkey";

-- LOAN assets are replaced by LoanDetail rows; remove them so the enum values can be dropped.
DELETE FROM "Asset" WHERE "category" = 'LOAN';

-- AlterEnum
BEGIN;
CREATE TYPE "AssetCategory_new" AS ENUM ('CASH', 'BANK', 'CREDIT', 'INVESTMENT');
ALTER TABLE "Asset" ALTER COLUMN "category" TYPE "AssetCategory_new" USING ("category"::text::"AssetCategory_new");
ALTER TYPE "AssetCategory" RENAME TO "AssetCategory_old";
ALTER TYPE "AssetCategory_new" RENAME TO "AssetCategory";
DROP TYPE "AssetCategory_old";
COMMIT;

-- AlterEnum
BEGIN;
CREATE TYPE "AssetSubtype_new" AS ENUM ('SAVINGS', 'CHECKING', 'E_WALLET', 'CREDIT_CARD', 'LINE_OF_CREDIT', 'STOCK', 'ETF', 'CRYPTO', 'MUTUAL_FUND', 'BOND');
ALTER TABLE "Asset" ALTER COLUMN "subtype" TYPE "AssetSubtype_new" USING ("subtype"::text::"AssetSubtype_new");
ALTER TYPE "AssetSubtype" RENAME TO "AssetSubtype_old";
ALTER TYPE "AssetSubtype_new" RENAME TO "AssetSubtype";
DROP TYPE "AssetSubtype_old";
COMMIT;

-- DropForeignKey
ALTER TABLE "LoanInstallment" DROP CONSTRAINT "LoanInstallment_expenseId_fkey";

-- DropIndex
DROP INDEX "LoanDetail_assetId_key";

-- DropIndex
DROP INDEX "LoanInstallment_dueDate_idx";

-- DropIndex
DROP INDEX "LoanInstallment_expenseId_key";

-- DropIndex
DROP INDEX "LoanInstallment_loanId_idx";

-- AlterTable
ALTER TABLE "Expense" ADD COLUMN     "loanInstallmentId" INTEGER,
ADD COLUMN     "paymentGroupId" TEXT,
ALTER COLUMN "amount" SET DATA TYPE DECIMAL(20,2);

-- Data migration: a paid installment is now an Expense pointing at it, not LoanInstallment.expenseId.
UPDATE "Expense" e
SET "loanInstallmentId" = li."id"
FROM "LoanInstallment" li
WHERE li."expenseId" = e."id";

-- AlterTable
ALTER TABLE "Income" ALTER COLUMN "amount" SET DATA TYPE DECIMAL(20,2);

-- AlterTable
ALTER TABLE "LoanDetail" DROP COLUMN "assetId",
DROP COLUMN "minimumPayment",
DROP COLUMN "nextDueDate",
ADD COLUMN     "icon" TEXT,
ADD COLUMN     "status" "LoanStatus" NOT NULL DEFAULT 'ACTIVE',
ALTER COLUMN "interestRate" DROP NOT NULL,
ALTER COLUMN "termMonths" DROP NOT NULL,
ALTER COLUMN "interestMethod" DROP NOT NULL,
ALTER COLUMN "interestPeriod" DROP NOT NULL;

-- AlterTable
ALTER TABLE "LoanInstallment" DROP COLUMN "amountPaid",
DROP COLUMN "expenseId",
DROP COLUMN "paidAt",
DROP COLUMN "status",
ADD COLUMN     "note" TEXT,
ADD COLUMN     "personalLoanId" INTEGER,
ADD COLUMN     "skippedAt" TIMESTAMP(3),
ADD COLUMN     "waivedAt" TIMESTAMP(3),
ALTER COLUMN "loanId" DROP NOT NULL;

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
    "loanId" INTEGER,
    "loanDetailId" INTEGER,
    "installmentId" INTEGER,
    "assetId" INTEGER,
    "type" "LoanPaymentType" NOT NULL,
    "amount" DECIMAL(20,2) NOT NULL,
    "date" TIMESTAMP(3) NOT NULL,
    "note" TEXT,
    "paymentGroupId" TEXT,

    CONSTRAINT "LoanPayment_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE INDEX "Loan_userId_status_idx" ON "Loan"("userId", "status");

-- CreateIndex
CREATE INDEX "LoanPayment_assetId_type_idx" ON "LoanPayment"("assetId", "type");

-- CreateIndex
CREATE INDEX "LoanPayment_loanId_date_idx" ON "LoanPayment"("loanId", "date");

-- CreateIndex
CREATE INDEX "LoanPayment_loanDetailId_date_idx" ON "LoanPayment"("loanDetailId", "date");

-- CreateIndex
CREATE INDEX "LoanPayment_installmentId_idx" ON "LoanPayment"("installmentId");

-- CreateIndex
CREATE INDEX "LoanPayment_paymentGroupId_idx" ON "LoanPayment"("paymentGroupId");

-- CreateIndex
CREATE INDEX "Expense_assetId_idx" ON "Expense"("assetId");

-- CreateIndex
CREATE INDEX "Expense_userId_date_idx" ON "Expense"("userId", "date");

-- CreateIndex
CREATE INDEX "Expense_loanInstallmentId_idx" ON "Expense"("loanInstallmentId");

-- CreateIndex
CREATE INDEX "Expense_paymentGroupId_idx" ON "Expense"("paymentGroupId");

-- CreateIndex
CREATE INDEX "Income_userId_date_idx" ON "Income"("userId", "date");

-- CreateIndex
CREATE INDEX "Income_assetId_idx" ON "Income"("assetId");

-- CreateIndex
CREATE INDEX "LoanDetail_userId_status_idx" ON "LoanDetail"("userId", "status");

-- CreateIndex
CREATE INDEX "LoanInstallment_loanId_dueDate_idx" ON "LoanInstallment"("loanId", "dueDate");

-- CreateIndex
CREATE INDEX "LoanInstallment_personalLoanId_dueDate_idx" ON "LoanInstallment"("personalLoanId", "dueDate");

-- CreateIndex
CREATE UNIQUE INDEX "LoanInstallment_personalLoanId_installmentNo_key" ON "LoanInstallment"("personalLoanId", "installmentNo");

-- CreateIndex
CREATE INDEX "Transfer_fromAssetId_idx" ON "Transfer"("fromAssetId");

-- CreateIndex
CREATE INDEX "Transfer_toAssetId_idx" ON "Transfer"("toAssetId");

-- CreateIndex
CREATE INDEX "Transfer_creditStatementId_idx" ON "Transfer"("creditStatementId");

-- CreateIndex
CREATE INDEX "Transfer_userId_date_idx" ON "Transfer"("userId", "date");

-- AddForeignKey
ALTER TABLE "LoanDetail" ADD CONSTRAINT "LoanDetail_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "LoanInstallment" ADD CONSTRAINT "LoanInstallment_personalLoanId_fkey" FOREIGN KEY ("personalLoanId") REFERENCES "Loan"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "Loan" ADD CONSTRAINT "Loan_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "LoanPayment" ADD CONSTRAINT "LoanPayment_loanId_fkey" FOREIGN KEY ("loanId") REFERENCES "Loan"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "LoanPayment" ADD CONSTRAINT "LoanPayment_loanDetailId_fkey" FOREIGN KEY ("loanDetailId") REFERENCES "LoanDetail"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "LoanPayment" ADD CONSTRAINT "LoanPayment_installmentId_fkey" FOREIGN KEY ("installmentId") REFERENCES "LoanInstallment"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "LoanPayment" ADD CONSTRAINT "LoanPayment_assetId_fkey" FOREIGN KEY ("assetId") REFERENCES "Asset"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "Expense" ADD CONSTRAINT "Expense_loanInstallmentId_fkey" FOREIGN KEY ("loanInstallmentId") REFERENCES "LoanInstallment"("id") ON DELETE SET NULL ON UPDATE CASCADE;
