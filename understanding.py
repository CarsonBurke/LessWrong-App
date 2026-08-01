import json 
import requests

ENDPOINT = "https://www.lesswrong.com/api/streamGraphql"
POST_ID = "eW7knx6zPSKzFc8iK"

POST_QUERY = """
query PostsPageWrapper($documentId: String) {
  post(input: {selector: {documentId: $documentId}}, allowNull: true) {
    result {
      _id
      title
      slug
      url
      postedAt
      baseScore
      voteCount
      commentCount
      contents {
        _id
        html
        plaintextDescription
        wordCount
      }
      user {
        _id
        displayName
        slug
      }
    }
  }
}
"""

def query_lesswrong(post_id: str):
    payload = [
        {
            "operationName": "PostPageWrapper",
            "variables": {
                "documentId": post_id
            },
            "query": POST_QUERY
        }
    ]