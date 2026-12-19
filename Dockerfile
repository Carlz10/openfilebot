# syntax=docker/dockerfile:1

# ---------------------------------------------------------------------------
# build: compile the fat jar exactly like CI does (Ant + Ivy on Ubuntu)
# ---------------------------------------------------------------------------
FROM eclipse-temurin:21-jdk AS build

RUN apt-get update \
	&& apt-get install -y --no-install-recommends ant ivy git \
	&& rm -rf /var/lib/apt/lists/*

WORKDIR /src

# resolve dependencies first so they are cached between source changes
COPY build.xml ivy.xml ./
COPY .git .git
COPY installer installer
COPY lib lib
RUN git config --global --add safe.directory /src \
	&& ant -lib /usr/share/java/ivy.jar resolve

COPY . .
RUN ant -lib /usr/share/java/ivy.jar fatjar \
	&& cp dist/openfilebot_*.jar /openfilebot.jar


# ---------------------------------------------------------------------------
# test: run the test suite (docker build --target test .)
# ---------------------------------------------------------------------------
FROM build AS test
RUN apt-get update \
	&& apt-get install -y --no-install-recommends ant-optional libmediainfo0v5 libjna-jni libchromaprint-tools \
	&& rm -rf /var/lib/apt/lists/*
ARG TEST_TARGET=test-ci
RUN ant -lib /usr/share/java/ivy.jar ${TEST_TARGET}


# ---------------------------------------------------------------------------
# runtime: headless OpenFileBot that polls /input and renames into /output
# ---------------------------------------------------------------------------
FROM eclipse-temurin:21-jre AS runtime

RUN apt-get update \
	&& apt-get install -y --no-install-recommends \
		libmediainfo0v5 libjna-jni libchromaprint-tools p7zip-full gosu tini \
		atomicparsley mkvtoolnix curl \
	&& rm -rf /var/lib/apt/lists/*

COPY --from=build /openfilebot.jar /opt/openfilebot/openfilebot.jar
COPY docker/openfilebot /usr/local/bin/openfilebot
COPY docker/entrypoint.sh /usr/local/bin/entrypoint.sh
COPY docker/embed-artwork /usr/local/bin/embed-artwork
RUN sed -i 's/\r$//' /usr/local/bin/openfilebot /usr/local/bin/entrypoint.sh /usr/local/bin/embed-artwork \
	&& chmod 755 /usr/local/bin/openfilebot /usr/local/bin/entrypoint.sh /usr/local/bin/embed-artwork

ENV PUID=1000 \
	PGID=1000 \
	INPUT_DIR=/input \
	OUTPUT_DIR=/output \
	DATA_DIR=/data \
	LANG=C.UTF-8 \
	LC_ALL=C.UTF-8

VOLUME ["/input", "/output", "/data"]

ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/entrypoint.sh"]
