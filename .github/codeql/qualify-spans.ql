import swift
import codeql.swift.dataflow.DataFlow

from ReturnStmt s, Expr value
where
  s.getFile().getRelativePath() = "Sources/VaporMacCore/AccountHelpers.swift" and
  value = s.getResult()
select s, s.getLocation().getStartLine() as line, s.getLocation().getStartColumn() as col,
  s.getLocation().getEndLine() as end, s.getLocation().getEndColumn() as endCol,
  value.getPrimaryQlClasses() as form, s.getEnclosingCallable().toString() as owner,
  count(Expr e | e = value and exists(DataFlow::exprNode(e))) as hasFlow
