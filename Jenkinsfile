pipeline {
    agent none

    options {
        disableConcurrentBuilds()
        timestamps()
    }

    stages {
        stage('CI') {
            agent {
                docker {
                    image 'maven:3.9.16-eclipse-temurin-21'
                }
            }

            environment {
                HOME = "${WORKSPACE}"
                MAVEN_OPTS = "-Dmaven.repo.local=${WORKSPACE}/.m2/repository"
                SONAR_USER_HOME = "${WORKSPACE}/.sonar"
            }

            stages {
                stage('Build') {
                    steps {
                        sh '''
                            mvn -B -ntp clean package -DskipTests

                            set -- target/spring-petclinic-rest-*.jar
                            test "$#" -eq 1
                            jar tf "$1" > target/jar-contents.txt
                            grep -q '^BOOT-INF/lib/.*[.]jar$' target/jar-contents.txt
                        '''
                    }
                }

                stage('Testing (JUnit + JaCoCo)') {
                    steps {
                        sh 'mvn -B -ntp test jacoco:report'
                        sh 'test -s target/site/jacoco/jacoco.xml'
                    }

                    post {
                        always {
                            junit 'target/surefire-reports/TEST-*.xml'
                        }
                    }
                }

                stage('Sonar') {
                    steps {
                        withSonarQubeEnv('sonarqube') {
                            sh '''
                                set +x
                                mvn -B -ntp org.sonarsource.scanner.maven:sonar-maven-plugin:5.1.0.4751:sonar \
                                    -Dsonar.projectKey=petclinic-rest \
                                    -Dsonar.host.url="$SONAR_HOST_URL" \
                                    -Dsonar.token="$SONAR_AUTH_TOKEN" \
                                    -Dsonar.coverage.jacoco.xmlReportPaths=target/site/jacoco/jacoco.xml
                            '''
                        }

                        timeout(time: 10, unit: 'MINUTES') {
                            waitForQualityGate abortPipeline: true
                        }

                        stash(
                            name: 'docker-build-context',
                            includes: 'pom.xml,Dockerfile,.dockerignore,target/spring-petclinic-rest-*.jar'
                        )
                    }
                }
            }
        }

        stage('DockerHub') {
            agent {
                docker {
                    image 'docker:29.8.0-cli'
                    args '--group-add 988 -v /var/run/docker.sock:/var/run/docker.sock'
                }
            }

            options {
                skipDefaultCheckout()
            }

            steps {
                dir('docker-build-context') {
                    deleteDir()
                    unstash 'docker-build-context'

                    script {
                        def pom = readMavenPom file: 'pom.xml'

                        withEnv(["IMAGE_NAME=${pom.artifactId}", "IMAGE_VERSION=${pom.version}"]) {
                            withCredentials([usernamePassword(
                                credentialsId: 'dockerhub-credentials',
                                usernameVariable: 'DOCKER_USERNAME',
                                passwordVariable: 'DOCKER_PASSWORD'
                            )]) {
                                sh '''
                                    set +x

                                    DOCKER_CONFIG=$(mktemp -d)
                                    export DOCKER_CONFIG
                                    builder=''

                                    cleanup() {
                                        if [ -n "$builder" ]; then
                                            docker buildx rm "$builder" >/dev/null 2>&1 || true
                                        fi
                                        rm -rf "$DOCKER_CONFIG"
                                    }
                                    trap cleanup EXIT

                                    printf '%s' "$DOCKER_PASSWORD" |
                                        docker login --username "$DOCKER_USERNAME" --password-stdin

                                    docker run --privileged --rm tonistiigi/binfmt --install amd64,arm64
                                    builder=$(docker buildx create --driver docker-container)
                                    docker buildx inspect "$builder" --bootstrap

                                    image="docker.io/$DOCKER_USERNAME/$IMAGE_NAME"
                                    docker buildx build \
                                        --builder "$builder" \
                                        --platform linux/amd64,linux/arm64 \
                                        --tag "$image:$IMAGE_VERSION" \
                                        --tag "$image:latest" \
                                        --push .
                                '''
                            }
                        }
                    }
                }
            }

            post {
                cleanup {
                    dir('docker-build-context') {
                        deleteDir()
                    }
                }
            }
        }
    }
}