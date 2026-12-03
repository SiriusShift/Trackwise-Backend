-- AlterTable
ALTER TABLE "Expense" ADD COLUMN     "paymentGroupId" TEXT;

-- AlterTable
ALTER TABLE "LoanPayment" ADD COLUMN     "paymentGroupId" TEXT;

-- CreateIndex
CREATE INDEX "Expense_paymentGroupId_idx" ON "Expense"("paymentGroupId");

-- CreateIndex
CREATE INDEX "LoanPayment_paymentGroupId_idx" ON "LoanPayment"("paymentGroupId");
