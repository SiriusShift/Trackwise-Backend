import { asyncHandler } from "../middleware/asyncHandler.js";
import * as loanService from "../services/loans.service.js";
export const getLoans = asyncHandler(async (req, res) => {
    const data = await loanService.getLoans(req.user.id, {
        isActive: req.query.isActive,
    });

    res.status(200).json({
        success: true,
        message: "Loans successfully fetched",
        ...data,
    });
});

export const postLoan = asyncHandler(async (req, res) => {
    const data = await loanService.postLoan(req.user.id, req.body);

    res.status(200).json({
        success: true,
        message: "Loan successfully created",
        ...data,
    });
});