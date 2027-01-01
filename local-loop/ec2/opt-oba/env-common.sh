export JAVA_HOME=/usr/lib/jvm/java-11-amazon-corretto
export PATH=$JAVA_HOME/bin:/usr/local/bin:/usr/bin:/bin
export AWS_DEFAULT_REGION=us-east-1
export BUNDLE=/data/oba-bundle
export JETTY=org.eclipse.jetty:jetty-maven-plugin:9.4.51.v20230217:run
export MAIN=/opt/oba/onebusaway-nyc
export PRED=/opt/oba/onebusaway-nyc-predictions
# Private IP of the tdm-proxy instance (repo nymta/tdm-proxy), which forwards requests to CamSys's prod TDM.
# To run an instance without the TDM, set this to an empty value in env-local.sh.
export OBA_TDM_HOST=172.31.1.21
gp(){ aws ssm get-parameter --name "$1" --with-decryption --query 'Parameter.Value' --output text; }
# Prints the Maven flags that configure bundle loading for an app.
# If OBA_TDM_HOST is set, the app downloads bundles from the TDM and loads the most recent one valid for today's date.
# Each app has its own directory because concurrent downloads to a shared directory can delete each other's files.
# If it is not set, the app loads the bundle in $BUNDLE and ignores its dates (batch mode).
bundle_opts(){
  if [ -n "${OBA_TDM_HOST:-}" ]; then
    local dir="/data/oba/bundles/$1"
    mkdir -p "$dir" || return 1
    echo "-Dbundle.location=$dir -Dbundle.mode.standalone=false -Dorg.onebusaway.nyc.tdm.bundle.batchmode=false -Dtdm.host=$OBA_TDM_HOST"
  else
    echo "-Dbundle.location=$BUNDLE -Dbundle.mode.standalone=true -Dorg.onebusaway.nyc.tdm.bundle.batchmode=true -Dtdm.host="
  fi
}
# Host-local overrides (deadband, archiver prefix, ...). Not installed by deploy.sh, so each
# host keeps its own values across deploys; absent = stock behavior.
[ -f /opt/oba/env-local.sh ] && source /opt/oba/env-local.sh
