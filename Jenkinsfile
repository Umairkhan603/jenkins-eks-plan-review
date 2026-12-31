properties([disableConcurrentBuilds(), buildDiscarder(logRotator(numToKeepStr: '15'))])

timeout(time: 20, unit: 'MINUTES') {
    node('tf-review') {
        try {
            stage('Checkout') {
                deleteDir()
                checkout scm
            }
            stage('Init') {
                sh 'bash ci/run.sh init'
            }
            stage('Format and validate') {
                sh 'bash ci/run.sh check'
            }
            String digest
            stage('Plan') {
                sh 'bash ci/run.sh plan'
                digest = sh(script: 'bash ci/run.sh digest', returnStdout: true).trim()
                echo "PLAN sha256=${digest}"
            }
            stage('Approval') {
                timeout(time: 5, unit: 'MINUTES') {
                    def reviewer = input id: 'Review09',
                        message: "Review the mock EKS summary in Plan. Record local receipt ${digest}?",
                        ok: 'Record locally', submitter: 'reviewer09',
                        submitterParameter: 'REVIEWER'
                    echo "APPROVED by=${reviewer} sha256=${digest}"
                }
            }
            stage('Apply receipt') {
                withEnv(["APPROVED_SHA=${digest}"]) {
                    sh 'bash ci/run.sh apply'
                }
            }
            stage('Verify and remove') {
                sh 'bash ci/run.sh verify'
            }
        } finally {
            deleteDir()
            echo 'PASS workspace cleared'
        }
    }
}
