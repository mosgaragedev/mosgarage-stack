sudo apt update

# Core GPU compute stack
sudo apt install -y \
  intel-opencl-icd \
  intel-level-zero-gpu \
  intel-media-va-driver-non-free \
  vainfo clinfo

# Monitoring
sudo apt install -y intel-gpu-tools
