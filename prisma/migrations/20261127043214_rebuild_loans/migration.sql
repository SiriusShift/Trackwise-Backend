/*
  Warnings:

  - The values [LOAN] on the enum `AssetCategory` will be removed. If these variants are still used in the database, this will fail.
  - The values [PERSONAL,HOME,AUTO] on the enum `AssetSubtype` will be removed. If these variants are still used in the database, this will fail.
  - You are about to drop the column `assetId` on the `LoanDetail` table. All the data in the column will be lost.
  - Added the required column `name` to the `LoanDetail` table without a default value. This is not possible if the table is not empty.
  - Added the required column `userId` to the `LoanDetail` table without a default value. This is not possible if the table is not empty.

*/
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

-- AlterEnum
ALTER TYPE "LoanPaymentType" ADD VALUE 'WRITE_OFF';

-- DropForeignKey
ALTER TABLE "LoanDetail" DROP CONSTRAINT "LoanDetail_assetId_fkey";

-- DropForeignKey
ALTER TABLE "LoanPayment" DROP CONSTRAINT "LoanPayment_assetId_fkey";

-- DropIndex
DROP INDEX "LoanDetail_assetId_key";

-- AlterTable
ALTER TABLE "LoanDetail" DROP COLUMN "assetId",
ADD COLUMN     "archivedAt" TIMESTAMP(3),
ADD COLUMN     "currency" TEXT NOT NULL DEFAULT 'PHP',
ADD COLUMN     "icon" TEXT,
ADD COLUMN     "includeInNetWorth" BOOLEAN NOT NULL DEFAULT true,
ADD COLUMN     "institution" TEXT,
ADD COLUMN     "name" TEXT NOT NULL,
ADD COLUMN     "status" "LoanStatus" NOT NULL DEFAULT 'ACTIVE',
ADD COLUMN     "userId" INTEGER NOT NULL;

-- AlterTable
ALTER TABLE "LoanPayment" ADD COLUMN     "loanDetailId" INTEGER,
ALTER COLUMN "loanId" DROP NOT NULL,
ALTER COLUMN "assetId" DROP NOT NULL;

-- CreateIndex
CREATE INDEX "LoanDetail_userId_status_idx" ON "LoanDetail"("userId", "status");

-- CreateIndex
CREATE INDEX "LoanPayment_loanDetailId_date_idx" ON "LoanPayment"("loanDetailId", "date");

-- CreateIndex
CREATE INDEX "LoanPayment_installmentId_idx" ON "LoanPayment"("installmentId");

-- AddForeignKey
ALTER TABLE "LoanDetail" ADD CONSTRAINT "LoanDetail_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "LoanPayment" ADD CONSTRAINT "LoanPayment_loanDetailId_fkey" FOREIGN KEY ("loanDetailId") REFERENCES "LoanDetail"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "LoanPayment" ADD CONSTRAINT "LoanPayment_assetId_fkey" FOREIGN KEY ("assetId") REFERENCES "Asset"("id") ON DELETE SET NULL ON UPDATE CASCADE;
-- A payment belongs to exactly one parent: an IOU or a bank loan
ALTER TABLE "LoanPayment" ADD CONSTRAINT "LoanPayment_one_parent"
  CHECK (("loanId" IS NULL) <> ("loanDetailId" IS NULL));

-- A write-off never touches an account (text cast: the enum value was added in this same migration)
ALTER TABLE "LoanPayment" ADD CONSTRAINT "LoanPayment_writeoff_no_asset"
  CHECK ("type"::text <> 'WRITE_OFF' OR "assetId" IS NULL);