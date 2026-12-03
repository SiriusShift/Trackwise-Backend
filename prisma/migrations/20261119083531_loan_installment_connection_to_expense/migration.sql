/*
  Warnings:

  - You are about to drop the `LoanInstallmentPayment` table. If the table is not empty, all the data it contains will be lost.

*/
-- DropForeignKey
ALTER TABLE "LoanInstallmentPayment" DROP CONSTRAINT "LoanInstallmentPayment_expenseId_fkey";

-- DropForeignKey
ALTER TABLE "LoanInstallmentPayment" DROP CONSTRAINT "LoanInstallmentPayment_loanInstallmentId_fkey";

-- AlterTable
ALTER TABLE "Expense" ADD COLUMN     "loanInstallmentId" INTEGER;

-- DropTable
DROP TABLE "LoanInstallmentPayment";

-- CreateIndex
CREATE INDEX "Expense_loanInstallmentId_idx" ON "Expense"("loanInstallmentId");

-- AddForeignKey
ALTER TABLE "Expense" ADD CONSTRAINT "Expense_loanInstallmentId_fkey" FOREIGN KEY ("loanInstallmentId") REFERENCES "LoanInstallment"("id") ON DELETE SET NULL ON UPDATE CASCADE;
