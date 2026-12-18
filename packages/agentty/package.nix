{
  lib,
  xibe,
}:
lib.warnOnInstantiate "'agentty' has been renamed to 'xibe'. Please update your references." xibe
// {
  passthru = xibe.passthru // {
    hideFromDocs = true;
    skipUpdate = true;
  };
}
