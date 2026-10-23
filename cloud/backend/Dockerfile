FROM python:3.12-slim
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
WORKDIR /app
COPY requirements.txt ./
RUN pip install --no-cache-dir -r requirements.txt
COPY workspace ./workspace
COPY alembic ./alembic
COPY alembic.ini ./
RUN useradd --create-home workspace && mkdir /app/private && chown workspace:workspace /app/private
USER workspace
CMD ["uvicorn", "workspace.app:app", "--host", "0.0.0.0", "--port", "8000", "--no-access-log"]
