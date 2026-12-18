
resource "helm_release" "floci" {
  name = "${local.name}-floci"
  chart = "${path.cwd}/floci/charts/floci"
  namespace = "floci"
  create_namespace = true
}
resource "helm_release" "floci2" {
  name = "${local.name}-floci2"
  chart = "${path.cwd}/floci/charts/floci"
  namespace = "floci"
  create_namespace = true
}