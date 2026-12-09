/*
  Warnings:

  - You are about to drop the column `loanInstallmentId` on the `Expense` table. All the data in the column will be lost.
  - You are about to drop the column `paymentGroupId` on the `Expense` table. All the data in the column will be lost.
  - You are about to drop the column `archivedAt` on the `LoanDetail` table. All the data in the column will be lost.
  - You are about to drop the column `currency` on the `LoanDetail` table. All the data in the column will be lost.
  - You are about to drop the column `icon` on the `LoanDetail` table. All the data in the column will be lost.
  - You are about to drop the column `includeInNetWorth` on the `LoanDetail` table. All the data in the column will be lost.
  - You are about to drop the column `institution` on the `LoanDetail` table. All the data in the column will be lost.
  - You are about to drop the column `name` on the `LoanDetail` table. All the data in the column will be lost.
  - You are about to drop the column `status` on the `LoanDetail` table. All the data in the column will be lost.
  - You are about to drop the column `userId` on the `LoanDetail` table. All the data in the column will be lost.
  - You are about to drop the column `note` on the `LoanInstallment` table. All the data in the column will be lost.
  - You are about to drop the column `personalLoanId` on the `LoanInstallment` table. All the data in the column will be lost.
  - You are about to drop the column `skippedAt` on the `LoanInstallment` table. All the data in the column will be lost.
  - You are about to drop the column `waivedAt` on the `LoanInstallment` table. All the data in the column will be lost.
  - You are about to drop the `Loan` table. If the table is not empty, all the data it contains will be lost.
  - You are about to drop the `LoanPayment` table. If the table is not empty, all the data it contains will be lost.
  - A unique constraint covering the columns `[assetId]` on the table `LoanDetail` will be added. If there are existing duplicate values, this will fail.
  - A unique constraint covering the columns `[expenseId]` on the table `LoanInstallment` will be added. If there are existing duplicate values, this will fail.
  - Added the required column `assetId` to the `LoanDetail` table without a default value. This is not possible if the table is not empty.
  - Added the required column `minimumPayment` to the `LoanDetail` table without a default value. This is not possible if the table is not empty.
  - Made the column `interestRate` on table `LoanDetail` required. This step will fail if there are existing NULL values in that column.
  - Made the column `termMonths` on table `LoanDetail` required. This step will fail if there are existing NULL values in that column.
  - Made the column `interestMethod` on table `LoanDetail` required. This step will fail if there are existing NULL values in that column.
  - Made the column `interestPeriod` on table `LoanDetail` required. This step will fail if there are existing NULL values in that column.
  - Made the column `loanId` on table `LoanInstallment` required. This step will fail if there are existing NULL values in that column.

*/
-- CreateEnum
CREATE TYPE "LoanInstallmentStatus" AS ENUM ('PENDING', 'PARTIAL', 'PAID', 'OVERDUE', 'CANCELLED', 'SKIPPED');

-- AlterEnum
ALTER TYPE "AssetCategory" ADD VALUE 'LOAN';

-- AlterEnum
-- This migration adds more than one value to an enum.
-- With PostgreSQL versions 11 and earlier, this is not possible
-- in a single migration. This can be worked around by creating
-- multiple migrations, each migration adding only one value to
-- the enum.


ALTER TYPE "AssetSubtype" ADD VALUE 'PERSONAL';
ALTER TYPE "AssetSubtype" ADD VALUE 'HOME';
ALTER TYPE "AssetSubtype" ADD VALUE 'AUTO';

-- DropForeignKey
ALTER TABLE "Expense" DROP CONSTRAINT "Expense_loanInstallmentId_fkey";

-- DropForeignKey
ALTER TABLE "Loan" DROP CONSTRAINT "Loan_userId_fkey";

-- DropForeignKey
ALTER TABLE "LoanDetail" DROP CONSTRAINT "LoanDetail_userId_fkey";

-- DropForeignKey
ALTER TABLE "LoanInstallment" DROP CONSTRAINT "LoanInstallment_personalLoanId_fkey";

-- DropForeignKey
ALTER TABLE "LoanPayment" DROP CONSTRAINT "LoanPayment_assetId_fkey";

-- DropForeignKey
ALTER TABLE "LoanPayment" DROP CONSTRAINT "LoanPayment_installmentId_fkey";

-- DropForeignKey
ALTER TABLE "LoanPayment" DROP CONSTRAINT "LoanPayment_loanDetailId_fkey";

-- DropForeignKey
ALTER TABLE "LoanPayment" DROP CONSTRAINT "LoanPayment_loanId_fkey";

-- DropIndex
DROP INDEX "Expense_assetId_idx";

-- DropIndex
DROP INDEX "Expense_loanInstallmentId_idx";

-- DropIndex
DROP INDEX "Expense_paymentGroupId_idx";

-- DropIndex
DROP INDEX "Expense_userId_date_idx";

-- DropIndex
DROP INDEX "Income_assetId_idx";

-- DropIndex
DROP INDEX "Income_userId_date_idx";

-- DropIndex
DROP INDEX "LoanDetail_userId_status_idx";

-- DropIndex
DROP INDEX "LoanInstallment_loanId_dueDate_idx";

-- DropIndex
DROP INDEX "LoanInstallment_personalLoanId_dueDate_idx";

-- DropIndex
DROP INDEX "LoanInstallment_personalLoanId_installmentNo_key";

-- DropIndex
DROP INDEX "Transfer_creditStatementId_idx";

-- DropIndex
DROP INDEX "Transfer_fromAssetId_idx";

-- DropIndex
DROP INDEX "Transfer_toAssetId_idx";

-- DropIndex
DROP INDEX "Transfer_userId_date_idx";

-- AlterTable
ALTER TABLE "Expense" DROP COLUMN "loanInstallmentId",
DROP COLUMN "paymentGroupId",
ALTER COLUMN "amount" SET DATA TYPE DECIMAL(65,30);

-- AlterTable
ALTER TABLE "Income" ALTER COLUMN "amount" SET DATA TYPE DECIMAL(65,30);

-- AlterTable
ALTER TABLE "LoanDetail" DROP COLUMN "archivedAt",
DROP COLUMN "currency",
DROP COLUMN "icon",
DROP COLUMN "includeInNetWorth",
DROP COLUMN "institution",
DROP COLUMN "name",
DROP COLUMN "status",
DROP COLUMN "userId",
ADD COLUMN     "assetId" INTEGER NOT NULL,
ADD COLUMN     "minimumPayment" DECIMAL(20,2) NOT NULL,
ADD COLUMN     "nextDueDate" TIMESTAMP(3),
ALTER COLUMN "interestRate" SET NOT NULL,
ALTER COLUMN "termMonths" SET NOT NULL,
ALTER COLUMN "interestMethod" SET NOT NULL,
ALTER COLUMN "interestPeriod" SET NOT NULL;

-- AlterTable
ALTER TABLE "LoanInstallment" DROP COLUMN "note",
DROP COLUMN "personalLoanId",
DROP COLUMN "skippedAt",
DROP COLUMN "waivedAt",
ADD COLUMN     "amountPaid" DECIMAL(20,2) NOT NULL DEFAULT 0,
ADD COLUMN     "expenseId" INTEGER,
ADD COLUMN     "paidAt" TIMESTAMP(3),
ADD COLUMN     "status" "LoanInstallmentStatus" NOT NULL DEFAULT 'PENDING',
ALTER COLUMN "loanId" SET NOT NULL;

-- AlterTable
ALTER TABLE "RecurringTransaction" ALTER COLUMN "amount" SET DATA TYPE DECIMAL(65,30);

-- AlterTable
ALTER TABLE "Transfer" ALTER COLUMN "amount" SET DATA TYPE DECIMAL(65,30);

-- DropTable
DROP TABLE "Loan";

-- DropTable
DROP TABLE "LoanPayment";

-- DropEnum
DROP TYPE "LoanDirection";

-- DropEnum
DROP TYPE "LoanPaymentType";

-- DropEnum
DROP TYPE "LoanStatus";

-- CreateIndex
CREATE UNIQUE INDEX "LoanDetail_assetId_key" ON "LoanDetail"("assetId");

-- CreateIndex
CREATE UNIQUE INDEX "LoanInstallment_expenseId_key" ON "LoanInstallment"("expenseId");

-- CreateIndex
CREATE INDEX "LoanInstallment_loanId_idx" ON "LoanInstallment"("loanId");

-- CreateIndex
CREATE INDEX "LoanInstallment_dueDate_idx" ON "LoanInstallment"("dueDate");

-- AddForeignKey
ALTER TABLE "LoanDetail" ADD CONSTRAINT "LoanDetail_assetId_fkey" FOREIGN KEY ("assetId") REFERENCES "Asset"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "LoanInstallment" ADD CONSTRAINT "LoanInstallment_expenseId_fkey" FOREIGN KEY ("expenseId") REFERENCES "Expense"("id") ON DELETE SET NULL ON UPDATE CASCADE;
