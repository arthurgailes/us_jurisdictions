#' test that jurisdiction output covers all (or vast majority) of continental US
#' area.
#'
#' DL states from tigris
#' union jurisdictions
#' st_sym_difference(usa, jurisdictions)
#' remaining area should be < 1% of us area
#' need to filter out Puerto Rico before difference
#'
