# The authors' code (IRLab-UDC/multiple-testing), built from our fork of it,
# randomized-tukey-power-reference, mounted as the submodule reference/ (issue
# #50). The submodule's pointer says which commit is built; it must be
# checked out first:
#
#     git submodule update --init docker/otero/reference
#
# Their README asks for JDK 11, and their pom.xml compiles at language level
# 11, but SystemModel.java calls ExecutorService.close(), which JDK 11's
# library does not have, so the build fails there. JDK 21 builds their code
# unchanged.
#
#     docker build -t otero docker/otero
#
# grid.patch (issue #18) makes the grid of their simulation experiment
# (simulations, metrics, systems, topics, effect steps) settable with Java
# system properties. Its defaults are their published values, and it does
# not touch the tests, so their jar behaves as published unless a property
# is given.
#
# The image holds their jar with its dependencies at
# /opt/otero/target/ecir25-1.0-jar-with-dependencies.jar, and the cross-check
# driver of issue #19 compiled against it in /opt/crosscheck.

# Pinned by digest, so the base does not move under the tag (a digest does
# not fit in 80 columns).
FROM maven:3.9.9-eclipse-temurin-21@sha256:3a4ab3276a087bf276f79cae96b1af04f53731bec53fb2e651aca79e4b10211e

RUN apt-get update \
    && apt-get install --yes --no-install-recommends patch \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /opt/otero
COPY grid.patch /tmp/
COPY reference/ /opt/otero/
RUN patch -p1 < /tmp/grid.patch \
    && mvn -q -B package -DskipTests

COPY CrossCheck.java /opt/crosscheck/
RUN javac \
    -cp /opt/otero/target/ecir25-1.0-jar-with-dependencies.jar \
    -d /opt/crosscheck \
    /opt/crosscheck/CrossCheck.java
