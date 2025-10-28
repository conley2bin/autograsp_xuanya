FROM ros:humble

ENV DEBIAN_FRONTEND=noninteractive

# Install only essential packages
RUN apt-get update && apt-get install -y \
    python3-pip \
    python3-pykdl \
    && rm -rf /var/lib/apt/lists/*

# Install Python dependencies
RUN pip3 install --no-cache-dir \
    numpy==1.24.3 \
    scipy==1.10.1 \
    matplotlib==3.7.2 \
    pyyaml==6.0.1 \
    pyserial==3.5

WORKDIR /workspace

# Copy projects
COPY Alicia_duo_sdk /workspace/Alicia_duo_sdk
COPY xuanya /workspace/xuanya
ARG CACHEBUST=1
COPY entrypoint.sh /workspace/entrypoint.sh

# Install SDK
RUN pip3 install -e /workspace/Alicia_duo_sdk --no-deps

# Set Python path
ENV PYTHONPATH="/workspace/Alicia_duo_sdk"

# Make scripts executable
RUN chmod +x /workspace/entrypoint.sh

ENTRYPOINT ["/workspace/entrypoint.sh"]