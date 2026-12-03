/*
  Warnings:

  - You are about to drop the column `direction` on the `LoanPayment` table. All the data in the column will be lost.
  - A unique constraint covering the columns `[personalLoanId,installmentNo]` on the table `LoanInstallment` will be added. If there are existing duplicate values, this will fail.

*/
-- DropIndex
DROP INDEX "LoanPayment_assetId_direction_type_idx";

-- AlterTable
ALTER TABLE "LoanInstallment" ADD COLUMN     "personalLoanId" INTEGER,
ALTER COLUMN "loanId" DROP NOT NULL;
ALTER TABLE "LoanInstallment"
  ADD CONSTRAINT "LoanInstallment_one_parent"
  CHECK (("loanId" IS NULL) <> ("personalLoanId" IS NULL));
  
-- AlterTable
ALTER TABLE "LoanPayment" DROP COLUMN "direction",
ADD COLUMN     "installmentId" INTEGER;

-- CreateIndex
CREATE INDEX "LoanInstallment_personalLoanId_dueDate_idx" ON "LoanInstallment"("personalLoanId", "dueDate");

-- CreateIndex
CREATE UNIQUE INDEX "LoanInstallment_personalLoanId_installmentNo_key" ON "LoanInstallment"("personalLoanId", "installmentNo");

-- CreateIndex
CREATE INDEX "LoanPayment_assetId_type_idx" ON "LoanPayment"("assetId", "type");

-- AddForeignKey
ALTER TABLE "LoanInstallment" ADD CONSTRAINT "LoanInstallment_personalLoanId_fkey" FOREIGN KEY ("personalLoanId") REFERENCES "Loan"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "LoanPayment" ADD CONSTRAINT "LoanPayment_installmentId_fkey" FOREIGN KEY ("installmentId") REFERENCES "LoanInstallment"("id") ON DELETE SET NULL ON UPDATE CASCADE;
