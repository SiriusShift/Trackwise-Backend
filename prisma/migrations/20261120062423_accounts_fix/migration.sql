/*
  Warnings:

  - You are about to drop the column `loanInstallmentId` on the `Expense` table. All the data in the column will be lost.
  - You are about to drop the `Loan` table. If the table is not empty, all the data it contains will be lost.
  - You are about to drop the `LoanPayment` table. If the table is not empty, all the data it contains will be lost.
  - A unique constraint covering the columns `[expenseId]` on the table `LoanInstallment` will be added. If there are existing duplicate values, this will fail.
  - Made the column `interestRate` on table `LoanDetail` required. This step will fail if there are existing NULL values in that column.
  - Made the column `termMonths` on table `LoanDetail` required. This step will fail if there are existing NULL values in that column.
  - Made the column `minimumPayment` on table `LoanDetail` required. This step will fail if there are existing NULL values in that column.
  - Made the column `interestMethod` on table `LoanDetail` required. This step will fail if there are existing NULL values in that column.
  - Made the column `interestPeriod` on table `LoanDetail` required. This step will fail if there are existing NULL values in that column.

*/
-- CreateEnum
CREATE TYPE "LoanInstallmentStatus" AS ENUM ('PENDING', 'PARTIAL', 'PAID', 'OVERDUE', 'CANCELLED', 'SKIPPED');

-- DropForeignKey
ALTER TABLE "Expense" DROP CONSTRAINT "Expense_loanInstallmentId_fkey";

-- DropForeignKey
ALTER TABLE "Loan" DROP CONSTRAINT "Loan_userId_fkey";

-- DropForeignKey
ALTER TABLE "LoanPayment" DROP CONSTRAINT "LoanPayment_assetId_fkey";

-- DropForeignKey
ALTER TABLE "LoanPayment" DROP CONSTRAINT "LoanPayment_loanId_fkey";

-- DropIndex
DROP INDEX "Expense_assetId_idx";

-- DropIndex
DROP INDEX "Expense_loanInstallmentId_idx";

-- DropIndex
DROP INDEX "Expense_userId_date_idx";

-- DropIndex
DROP INDEX "Income_assetId_idx";

-- DropIndex
DROP INDEX "Income_userId_date_idx";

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
ALTER COLUMN "amount" SET DATA TYPE DECIMAL(65,30);

-- AlterTable
ALTER TABLE "Income" ALTER COLUMN "amount" SET DATA TYPE DECIMAL(65,30);

-- AlterTable
ALTER TABLE "LoanDetail" ADD COLUMN     "nextDueDate" TIMESTAMP(3),
ALTER COLUMN "interestRate" SET NOT NULL,
ALTER COLUMN "termMonths" SET NOT NULL,
ALTER COLUMN "minimumPayment" SET NOT NULL,
ALTER COLUMN "interestMethod" SET NOT NULL,
ALTER COLUMN "interestPeriod" SET NOT NULL;

-- AlterTable
ALTER TABLE "LoanInstallment" ADD COLUMN     "amountPaid" DECIMAL(20,2) NOT NULL DEFAULT 0,
ADD COLUMN     "expenseId" INTEGER,
ADD COLUMN     "lateFeeCharged" DECIMAL(20,2) NOT NULL DEFAULT 0,
ADD COLUMN     "paidAt" TIMESTAMP(3),
ADD COLUMN     "status" "LoanInstallmentStatus" NOT NULL DEFAULT 'PENDING';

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
CREATE UNIQUE INDEX "LoanInstallment_expenseId_key" ON "LoanInstallment"("expenseId");

-- AddForeignKey
ALTER TABLE "LoanInstallment" ADD CONSTRAINT "LoanInstallment_expenseId_fkey" FOREIGN KEY ("expenseId") REFERENCES "Expense"("id") ON DELETE SET NULL ON UPDATE CASCADE;
