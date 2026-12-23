# The authors' code (IRLab-UDC/multiple-testing), built at the commit the
# paper's replication uses.
#
# Their README asks for JDK 11, and their pom.xml compiles at language level
# 11, but SystemModel.java calls ExecutorService.close(), which JDK 11's
# library does not have, so the build fails there. JDK 21 builds their code
# unchanged.
#
#     docker build -t otero docker/otero
#
# The image holds their jar with its dependencies at
# /opt/otero/target/ecir25-1.0-jar-with-dependencies.jar, and the cross-check
# driver of issue #19 compiled against it in /opt/crosscheck.

# Pinned by digest, so the base does not move under the tag (a digest does
# not fit in 80 columns).
FROM maven:3.9.9-eclipse-temurin-21@sha256:3a4ab3276a087bf276f79cae96b1af04f53731bec53fb2e651aca79e4b10211e

ARG COMMIT=e6bcc5c0f95372876590707ba36fe2aa70c1472e

WORKDIR /opt/otero
ADD https://github.com/IRLab-UDC/multiple-testing/archive/${COMMIT}.tar.gz \
    /tmp/otero.tar.gz
RUN tar -xzf /tmp/otero.tar.gz --strip-components=1 \
    && rm /tmp/otero.tar.gz \
    && mvn -q -B package -DskipTests

COPY CrossCheck.java /opt/crosscheck/
RUN javac \
    -cp /opt/otero/target/ecir25-1.0-jar-with-dependencies.jar \
    -d /opt/crosscheck \
    /opt/crosscheck/CrossCheck.java
