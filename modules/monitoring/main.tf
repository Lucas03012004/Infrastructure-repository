resource "azurerm_log_analytics_workspace" "main" {
  name                = "log-${var.name_prefix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  tags                = var.tags
}

resource "azurerm_application_insights" "main" {
  name                = "appi-${var.name_prefix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  workspace_id        = azurerm_log_analytics_workspace.main.id
  application_type    = "web"
  tags                = var.tags
}

resource "azurerm_monitor_action_group" "ops" {
  name                = "ag-ops-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  short_name          = "opsalert"
  tags                = var.tags

  email_receiver {
    name          = "team-email"
    email_address = var.alert_email
  }
}

# Alerte 1 : Disponibilite (Health Probe Load Balancer < 100%)
resource "azurerm_monitor_metric_alert" "lb_availability" {
  name                = "alert-lb-health-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  scopes              = [var.lb_id]
  description         = "Alerte declenchee si le backend applicatif ne repond plus a la sonde /health"
  severity            = 1
  frequency           = "PT1M"
  window_size         = "PT5M"
  tags                = var.tags

  criteria {
    metric_namespace = "Microsoft.Network/loadBalancers"
    metric_name      = "DipAvailability"
    aggregation      = "Average"
    operator         = "LessThan"
    threshold        = 100
  }

  action {
    action_group_id = azurerm_monitor_action_group.ops.id
  }
}

# Alerte 2 : Erreurs applicatives HTTP (Failed Requests > 0 sur 5 min)
resource "azurerm_monitor_metric_alert" "app_failed_requests" {
  name                = "alert-http-errors-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  scopes              = [azurerm_application_insights.main.id]
  description         = "Alerte declenchee en cas d'erreurs HTTP 5xx ou exceptions serveur"
  severity            = 2
  frequency           = "PT5M"
  window_size         = "PT5M"
  tags                = var.tags

  criteria {
    metric_namespace = "microsoft.insights/components"
    metric_name      = "requests/failed"
    aggregation      = "Count"
    operator         = "GreaterThan"
    threshold        = 0
  }

  action {
    action_group_id = azurerm_monitor_action_group.ops.id
  }
}

# Alerte 3 : FinOps - Budget mensuel sur le Resource Group (plafond 50, alerte a 80%)
resource "azurerm_consumption_budget_resource_group" "monthly" {
  name              = "budget-${var.name_prefix}"
  resource_group_id = var.resource_group_id
  amount            = 50
  time_grain        = "Monthly"

  time_period {
    start_date = var.budget_start_date
  }

  notification {
    enabled        = true
    threshold      = 80.0
    operator       = "GreaterThan"
    contact_emails = [var.alert_email]
  }
}

# Tableau de bord Azure Monitor provisionne en IaC
resource "azurerm_portal_dashboard" "main" {
  name                = "dash-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags

  dashboard_properties = jsonencode({
    lenses = {
      "0" = {
        order = 0
        parts = {
          "0" = {
            position = {
              x       = 0
              y       = 0
              colSpan = 6
              rowSpan = 4
            }
            metadata = {
              type = "Extension/HubsExtension/PartType/MonitorChartPart"
              inputs = [
                {
                  name = "options"
                  value = {
                    chart = {
                      title = "Load Balancer - Disponibilite Backend (%)"
                      metrics = [
                        {
                          resourceMetadata = {
                            id = var.lb_id
                          }
                          name            = "DipAvailability"
                          aggregationType = 4
                          namespace       = "microsoft.network/loadbalancers"
                        }
                      ]
                    }
                  }
                }
              ]
            }
          }
          "1" = {
            position = {
              x       = 6
              y       = 0
              colSpan = 6
              rowSpan = 4
            }
            metadata = {
              type = "Extension/HubsExtension/PartType/MonitorChartPart"
              inputs = [
                {
                  name = "options"
                  value = {
                    chart = {
                      title = "Application Insights - Requetes en echec"
                      metrics = [
                        {
                          resourceMetadata = {
                            id = azurerm_application_insights.main.id
                          }
                          name            = "requests/failed"
                          aggregationType = 1
                          namespace       = "microsoft.insights/components"
                        }
                      ]
                    }
                  }
                }
              ]
            }
          }
        }
      }
    }
    metadata = {
      model = {
        timeRange = {
          value = {
            relative = {
              duration = 24
              timeUnit = 1
            }
          }
          type = "MsPortalFx.Composition.Configuration.ValueTypes.TimeRange"
        }
      }
    }
  })
}
