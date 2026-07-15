FROM python:3.12-slim

# Pinned: this is an always-on service; avoid surprise breakage on rebuild.
RUN pip install --no-cache-dir reolink_aio==0.21.4

WORKDIR /app
COPY listener.py /app/listener.py

CMD ["python", "-u", "listener.py"]
