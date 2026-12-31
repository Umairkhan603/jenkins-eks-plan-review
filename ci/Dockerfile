FROM jenkins/jenkins:lts-jdk21@sha256:161ec15b027ea80911256552191034bf2aaede1aa39dd06ca1fef60d9b585be5
USER root
RUN apt-get update && apt-get install -y --no-install-recommends python3
USER jenkins
RUN jenkins-plugin-cli --plugins workflow-aggregator git pipeline-input-step
COPY bootstrap.groovy /usr/share/jenkins/ref/init.groovy.d/review.groovy
COPY exercise.py /opt/exercise.py
COPY mirror.hcl /opt/mirror.hcl
ENV TF_CLI_CONFIG_FILE=/opt/mirror.hcl \
    CHECKPOINT_DISABLE=1 \
    JAVA_OPTS="-Djenkins.install.runSetupWizard=false -Dhudson.plugins.git.GitSCM.ALLOW_LOCAL_CHECKOUT=true" \
    JENKINS_OPTS="--httpListenAddress=127.0.0.1"
