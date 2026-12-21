FROM python:3.14-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY vote/ ./vote/
RUN useradd --uid 1000 --no-create-home --shell /usr/sbin/nologin app
USER 1000
ARG APP_VERSION=dev
ENV APP_VERSION=$APP_VERSION
EXPOSE 8080
CMD ["uvicorn", "vote.main:app", "--host", "0.0.0.0", "--port", "8080"]