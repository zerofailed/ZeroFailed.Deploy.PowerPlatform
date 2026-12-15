# <copyright file="_getPowerPlatformBillingPolicyMoveMessage.Tests.ps1" company="Endjin Limited">
# Copyright (c) Endjin Limited. All rights reserved.
# </copyright>

BeforeAll {
    # sut
    . $PSCommandPath.Replace('.Tests.ps1', '.ps1')
}

Describe '_getPowerPlatformBillingPolicyMoveMessage' {

    It 'should name the environment and both policies, and say how to fix it' {
        _getPowerPlatformBillingPolicyMoveMessage -Domain 'contoso-test' -CurrentPolicyName 'Fabrikam' -PolicyName 'Contoso' |
            Should -BeExactly "The environment 'contoso-test' is linked to the billing policy 'Fabrikam', not to 'Contoso'. The deployment doesn't move an environment to another billing policy, because that changes which Azure subscription pays for it. Remove the environment from 'Fabrikam', or set 'ppBillingPolicy' to that policy's settings."
    }
}
