FROM python:3.13-slim

RUN useradd -m -u 1000 user

USER user
ENV HOME=/home/user \
    PATH=/home/user/.local/bin:$PATH \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

WORKDIR $HOME/app

# Install dependencies before copying the full source tree for better caching.
COPY --chown=user requirements.txt ./
RUN pip install --no-cache-dir --upgrade pip && \
    pip install --no-cache-dir -r requirements.txt

# Copy application code.
COPY --chown=user . ./

# Ensure runtime-writable directories exist for logs and ChromaDB.
RUN mkdir -p logs data/chroma

# Build the KB index during image build when it is not already bundled.
RUN if [ ! -f "data/chroma/chroma.sqlite3" ]; then python data/kb/build_index.py; fi

EXPOSE 8501

# Use Python for the healthcheck so the image does not depend on curl.
HEALTHCHECK --interval=30s --timeout=5s --start-period=60s --retries=3 \
  CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8501/_stcore/health', timeout=5)"

ENTRYPOINT ["streamlit", "run", "ui/app.py", "--server.port=8501", "--server.address=0.0.0.0"]
