from typing import Any

from fastapi import HTTPException, status


class AppException(HTTPException):
    def __init__(
        self,
        code: str,
        message: str,
        status_code: int = status.HTTP_400_BAD_REQUEST,
        details: list[dict[str, Any]] | None = None,
    ):
        super().__init__(status_code=status_code, detail=message)
        self.code = code
        self.message = message
        self.details = details or []


class BadRequestException(AppException):
    def __init__(
        self,
        code: str = "BAD_REQUEST",
        message: str = "Yêu cầu không hợp lệ",
        details: list[dict[str, Any]] | None = None,
    ):
        super().__init__(code=code, message=message, status_code=status.HTTP_400_BAD_REQUEST, details=details)


class UnauthorizedException(AppException):
    def __init__(self, code: str = "UNAUTHORIZED", message: str = "Chưa đăng nhập hoặc phiên đăng nhập không hợp lệ"):
        super().__init__(code=code, message=message, status_code=status.HTTP_401_UNAUTHORIZED)


class ForbiddenException(AppException):
    def __init__(self, code: str = "FORBIDDEN", message: str = "Bạn không có quyền thực hiện hành động này"):
        super().__init__(code=code, message=message, status_code=status.HTTP_403_FORBIDDEN)


class NotFoundException(AppException):
    def __init__(self, code: str = "NOT_FOUND", message: str = "Không tìm thấy dữ liệu yêu cầu"):
        super().__init__(code=code, message=message, status_code=status.HTTP_404_NOT_FOUND)


class ConflictException(AppException):
    def __init__(self, code: str = "CONFLICT", message: str = "Xung đột trạng thái dữ liệu"):
        super().__init__(code=code, message=message, status_code=status.HTTP_409_CONFLICT)


class RateLimitException(AppException):
    def __init__(
        self,
        code: str = "RATE_LIMITED",
        message: str = "Thao tác quá nhanh",
        details: list[dict[str, Any]] | None = None,
    ):
        super().__init__(
            code=code,
            message=message,
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
            details=details,
        )
