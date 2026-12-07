/**
 * AccountHelpers is compiled into both products. Every returned value in this source
 * must belong to a callable and participate in data flow. A combined Mac/iPhone database
 * can retain all source bytes and typed expressions while assigning a body multiple parents.
 * CodeQL expects a unique immediate parent and cannot connect these bodies to their enclosing functions.
 */
import swift
import codeql.swift.dataflow.DataFlow
import codeql.swift.generated.ParentChild

from File f
where f.getRelativePath() = "Sources/VaporMacCore/AccountHelpers.swift"
select f.getRelativePath() as source,
  count(ReturnStmt s | s.getFile() = f and s.hasResult()) as returns,
  count(ReturnStmt s | s.getFile() = f and exists(s.getResult().getEnclosingCallable())) as attached,
  count(ReturnStmt s | s.getFile() = f and exists(DataFlow::exprNode(s.getResult()))) as dataFlow,
  count(AstNode n |
    n.getFile() = f and
    exists(Element first, Element second |
      first != second and getImmediateChild(first, _) = n and getImmediateChild(second, _) = n
    )
  ) as ambiguous
