// Only loaded inside the disposable network-isolated test controller.
import hudson.model.Node
import hudson.plugins.git.BranchSpec
import hudson.plugins.git.GitSCM
import hudson.plugins.git.UserRemoteConfig
import hudson.security.FullControlOnceLoggedInAuthorizationStrategy
import hudson.security.HudsonPrivateSecurityRealm
import hudson.slaves.DumbSlave
import hudson.slaves.JNLPLauncher
import jenkins.model.Jenkins
import org.jenkinsci.plugins.workflow.cps.CpsScmFlowDefinition
import org.jenkinsci.plugins.workflow.job.WorkflowJob

def j = Jenkins.get()
j.numExecutors = 0
def realm = new HudsonPrivateSecurityRealm(false)
def password = UUID.randomUUID().toString()
realm.createAccount('reviewer09', password)
j.securityRealm = realm
def policy = new FullControlOnceLoggedInAuthorizationStrategy()
policy.allowAnonymousRead = false
j.authorizationStrategy = policy

def agent = new DumbSlave('worker', '/tmp/worker', new JNLPLauncher())
agent.numExecutors = 1
agent.mode = Node.Mode.EXCLUSIVE
agent.labelString = 'tf-review'
j.addNode(agent)
def remote = new UserRemoteConfig('file:///tmp/source.git', null, null, null)
def scm = new GitSCM([remote], [new BranchSpec('*/main')], false, [], null, null, [])
def job = j.createProject(WorkflowJob, 'review')
job.definition = new CpsScmFlowDefinition(scm, 'Jenkinsfile')
job.save()
j.save()
new File('/tmp/worker-key').text = agent.toComputer().getJnlpMac()
new File('/tmp/test-auth').text = password
