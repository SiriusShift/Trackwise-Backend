/*
  Warnings:

  - You are about to drop the column `paidAt` on the `LoanInstallment` table. All the data in the column will be lost.
  - You are about to drop the column `status` on the `LoanInstallment` table. All the data in the column will be lost.

*/
-- AlterTable
ALTER TABLE "LoanInstallment" DROP COLUMN "paidAt",
DROP COLUMN "status";

-- DropEnum
DROP TYPE "LoanInstallmentStatus";
