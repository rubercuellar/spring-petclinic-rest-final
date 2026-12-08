pipeline {
    agent { label 'ubuntu-devops' }
    tools {
        jdk 'jdk21'
        maven 'maven3'
    }
    options {
        skipDefaultCheckout()
        disableConcurrentBuilds()
        timestamps()
    }
    parameters {
        booleanParam(name: 'PUBLISH', defaultValue: false, description: 'Publish artifacts after a successful Quality Gate')
        string(name: 'DOCKERHUB_IMAGE', defaultValue: '', description: 'Docker Hub namespace/repository')
    }
    stages {
        stage('Build') {
            steps {
                deleteDir()
                checkout scm
                sh 'mvn -B -ntp clean compile'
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
                    archiveArtifacts artifacts: 'target/site/jacoco/jacoco.xml', allowEmptyArchive: true
                }
            }
        }
        stage('Sonar') {
            steps {
                withSonarQubeEnv('SonarQube') {
                    sh '''
                        set +x
                        mvn -B -ntp org.sonarsource.scanner.maven:sonar-maven-plugin:5.1.0.4751:sonar \
                            -Dsonar.projectKey=petclinic-rest \
                            -Dsonar.host.url="$SONAR_HOST_URL" \
                            -Dsonar.token="$SONAR_AUTH_TOKEN" \
                            -Dsonar.coverage.jacoco.xmlReportPaths=target/site/jacoco/jacoco.xml
                    '''
                }
            }
        }
        stage('Quality Gate') {
            steps {
                timeout(time: 10, unit: 'MINUTES') {
                    waitForQualityGate abortPipeline: true
                }
            }
        }
        stage('Package FAT JAR') {
            steps {
                sh '''
                    mvn -B -ntp -DskipTests package
                    set -- target/spring-petclinic-rest-*.jar
                    test "$#" -eq 1
                    jar tf "$1" > target/jar-contents.txt
                    grep -q '^BOOT-INF/lib/.*[.]jar$' target/jar-contents.txt
                '''
                archiveArtifacts artifacts: 'target/spring-petclinic-rest-*.jar', fingerprint: true
            }
        }
        stage('Publish to Docker Hub') {
            when {
                expression { params.PUBLISH }
            }
            steps {
                withCredentials([usernamePassword(credentialsId: 'dockerhub-credentials', usernameVariable: 'DOCKERHUB_USER', passwordVariable: 'DOCKERHUB_TOKEN')]) {
                    sh '''
                        set +x
                        printf '%s\n' "$DOCKERHUB_IMAGE" | grep -Eq '^[a-z0-9][a-z0-9_-]*/[a-z0-9][a-z0-9._-]*$' || {
                            echo 'Set DOCKERHUB_IMAGE to namespace/repository.' >&2
                            exit 1
                        }
                        export DOCKER_CONFIG
                        DOCKER_CONFIG=$(mktemp -d)
                        trap 'rm -rf "$DOCKER_CONFIG"' EXIT
                        image="docker.io/$DOCKERHUB_IMAGE:$(git rev-parse --short=12 HEAD)"
                        printf '%s' "$DOCKERHUB_TOKEN" | docker login --username "$DOCKERHUB_USER" --password-stdin
                        docker build --pull --tag "$image" .
                        docker push "$image"
                    '''
                }
            }
        }
    }
}
