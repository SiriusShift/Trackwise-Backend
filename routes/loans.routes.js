import { Router } from "express";
import { getLoans } from "../controllers/loans.controller.js";
import { requireAuth } from "../middleware/requireAuth.js";
import catchAsync from "../utils/catchAsync.js";

const router = Router();


router.route("/").get(requireAuth, catchAsync(getLoans))
// .post(requireAuth, catchAsync())
export default router;
