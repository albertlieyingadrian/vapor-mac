import swift
import codeql.swift.controlflow.CfgNodes
import codeql.swift.dataflow.DataFlow
import codeql.swift.generated.ParentChild

from Function fn, BraceStmt body, ReturnStmt s, Expr value
where
  body = fn.getBody() and s = body.getElement(0) and not exists(body.getElement(1)) and
  s.getFile().getRelativePath() = "Sources/VaporMacCore/AccountHelpers.swift" and
  value = s.getResult()
select s.getLocation().getStartLine() as line, s.getLocation().getStartColumn() as col,
  fn.toString() as function, value.getPrimaryQlClasses() as form, value.toString() as expression,
  count(ReturnStmt owned | owned = s and exists(owned.getResult().getEnclosingCallable())) as hasOwner,
  count(CfgNode n | n.getAstNode().asAstNode() = s) as returnCfg,
  count(ExprCfgNode n | n.getExpr() = value) as exprCfg,
  count(Expr v | v = value and exists(DataFlow::exprNode(v))) as exprInFlow,
  count(Expr child | child = getImmediateChild(value, _) and exists(DataFlow::exprNode(child))) as childrenInFlow
