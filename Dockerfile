FROM osrf/ros:jazzy-desktop

# Set environment variables to non-interactive to avoid prompts during build
ENV DEBIAN_FRONTEND=noninteractive

# 1. Install System Dependencies and Build Tools
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    cmake \
    git \
    wget \
    unzip \
    libgoogle-glog-dev \
    libgflags-dev \
    libatlas-base-dev \
    libsuitesparse-dev \
    python3-pip \
    # Eigen 3.4.0 is the default in Ubuntu 24.04
    libeigen3-dev \
    && rm -rf /var/lib/apt/lists/*

# 2. Build Ceres Solver 2.1.0 from source
WORKDIR /tmp
RUN git clone -b 2.1.0 https://github.com/ceres-solver/ceres-solver.git \
    && cd ceres-solver \
    && mkdir build && cd build \
    && cmake .. -DBUILD_TESTING=OFF -DBUILD_EXAMPLES=OFF -DCXSPARSE=OFF \
    && make -j$(nproc) \
    && make install \
    && cd /tmp && rm -rf ceres-solver

# 3. Build OpenCV 4.8.0 from source
# This step can take 15-30 minutes depending on your CPU
WORKDIR /tmp
RUN wget -O opencv.zip https://github.com/opencv/opencv/archive/4.8.0.zip \
    && wget -O opencv_contrib.zip https://github.com/opencv/opencv_contrib/archive/4.8.0.zip \
    && unzip opencv.zip && unzip opencv_contrib.zip \
    && cd opencv-4.8.0 \
    && mkdir build && cd build \
    && cmake -D CMAKE_BUILD_TYPE=RELEASE \
        -D CMAKE_INSTALL_PREFIX=/usr/local \
        -D OPENCV_EXTRA_MODULES_PATH=/tmp/opencv_contrib-4.8.0/modules \
        -D WITH_TBB=ON \
        -D WITH_V4L=ON \
        -D WITH_QT=OFF \
        -D WITH_OPENGL=ON \
        -D WITH_GSTREAMER=ON \
        -D OPENCV_GENERATE_PKGCONFIG=ON \
        .. \
    && make -j$(nproc) \
    && make install \
    && ldconfig \
    && cd /tmp && rm -rf opencv*

# 4. Setup ROS 2 Workspace
WORKDIR /root/ros2_ws/src

# Clone VINS-MONO-ROS2
COPY . .

# Clone vision_opencv (cv_bridge)
# We MUST rebuild this against our custom OpenCV 4.8.0 to prevent segfaults
RUN git clone -b rolling https://github.com/ros-perception/vision_opencv.git

# 5. Build the Workspace
WORKDIR /root/ros2_ws
SHELL ["/bin/bash", "-c"]
# First build cv_bridge and vision_opencv (dependencies)
RUN source /opt/ros/jazzy/setup.bash && \
    sudo apt update && \
    sudo apt install ros-jazzy-rmw-cyclonedds-cpp -y && \
    colcon build --packages-select cv_bridge image_geometry vision_opencv --cmake-args -DCMAKE_BUILD_TYPE=Release
# Then build the rest with the install space sourced
RUN source /opt/ros/jazzy/setup.bash && \
    source install/setup.bash && \
    colcon build --cmake-args -DCMAKE_BUILD_TYPE=Release

# # 6. Source the workspace automatically in bash
RUN echo "source /opt/ros/jazzy/setup.bash" >> ~/.bashrc && \
    echo "source /root/ros2_ws/install/setup.bash" >> ~/.bashrc

CMD ["/bin/bash"]