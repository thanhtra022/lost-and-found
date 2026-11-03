from pydantic import field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8", extra="ignore")

    PROJECT_NAME: str = "Ứng dụng Quản lý Đồ vật Thất lạc - Cao Thắng"
    ENV: str = "dev"
    API_V1_PREFIX: str = "/api/v1"

    DATABASE_URL: str = "mysql+pymysql://root:123456@localhost:3306/lost_and_found_db?charset=utf8mb4"

    JWT_SECRET: str = "lost-and-found-super-secret-jwt-key-min-32-chars-caothang-2026"
    ALGORITHM: str = "HS256"
    ACCESS_TOKEN_MINUTES: int = 15
    REFRESH_TOKEN_DAYS: int = 30
    OTP_EXPIRE_MINUTES: int = 10

    ALLOWED_EMAIL_DOMAIN: str = "caothang.edu.vn"

    CLOUDINARY_CLOUD_NAME: str = ""
    CLOUDINARY_API_KEY: str = ""
    CLOUDINARY_API_SECRET: str = ""
    CLOUDINARY_URL: str = ""

    SMTP_HOST: str = ""
    SMTP_PORT: int = 587
    SMTP_USER: str = ""
    SMTP_PASSWORD: str = ""
    SMTP_FROM: str = "noreply@caothang.edu.vn"

    MAIL_HOST: str = ""
    MAIL_PORT: int | None = None
    MAIL_USERNAME: str = ""
    MAIL_PASSWORD: str = ""

    CORS_ORIGINS: str | list[str] = "*"

    ADMIN_EMAIL: str = "admin@caothang.edu.vn"
    ADMIN_PASSWORD: str = "ChangeMe123"

    @field_validator("CORS_ORIGINS", mode="before")
    @classmethod
    def assemble_cors_origins(cls, v: str | list[str]) -> list[str]:
        if isinstance(v, str) and not v.startswith("["):
            return [i.strip() for i in v.split(",") if i.strip()]
        elif isinstance(v, list):
            return v
        return ["*"]

    def model_post_init(self, __context: object) -> None:
        if self.MAIL_HOST and not self.SMTP_HOST:
            self.SMTP_HOST = self.MAIL_HOST
        if self.MAIL_PORT and self.MAIL_PORT > 0:
            self.SMTP_PORT = self.MAIL_PORT
        if self.MAIL_USERNAME and not self.SMTP_USER:
            self.SMTP_USER = self.MAIL_USERNAME
        if self.MAIL_PASSWORD and not self.SMTP_PASSWORD:
            self.SMTP_PASSWORD = self.MAIL_PASSWORD
        if self.SMTP_FROM == "noreply@caothang.edu.vn" and self.SMTP_USER:
            self.SMTP_FROM = self.SMTP_USER


settings = Settings()
